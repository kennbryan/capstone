"""Server-only adapter for the deployed WellBeing Hub Stage 10F gateway.

Reads the caller's latest consented assessment summary from shared PostgreSQL
using the restricted `chatbot_app` login and a transaction-bound HMAC-SHA256
signature. Never cache, persist, log, or return raw gateway payloads to mobile.
"""

import asyncio
from collections.abc import Callable
from datetime import datetime
import hashlib
import hmac
import json
import os
from pathlib import Path
import re
from typing import TYPE_CHECKING, Any
from urllib.parse import urlsplit
from uuid import UUID

import httpx
import psycopg
from psycopg.rows import dict_row

from .config import ROOT

if TYPE_CHECKING:
    from .config import Settings

BOUNDS = {
    "depression": (9, 13, 20, 27),
    "anxiety": (7, 9, 14, 19),
    "stress": (14, 18, 25, 33),
}
CATEGORIES = ("NORMAL", "MILD", "MODERATE", "SEVERE", "EXTREMELY_SEVERE")
CATEGORY_LABELS_ID = {
    "NORMAL": "Normal",
    "MILD": "Ringan",
    "MODERATE": "Sedang",
    "SEVERE": "Berat",
    "EXTREMELY_SEVERE": "Sangat berat",
}


class AuthenticationRequired(Exception):
    pass


class AssessmentUnavailable(Exception):
    pass


def _validate_and_minimize(result: Any, actor: str) -> dict[str, Any]:
    if not isinstance(result, dict) or result.get("schemaVersion") != "1" or result.get("subjectUserId") != actor:
        raise ValueError("Invalid result")
    UUID(result["assessmentSessionId"])
    report = result["report"]
    UUID(report["reportId"])
    if report["status"] not in ("PENDING", "GENERATED"):
        raise ValueError("Invalid report")
    date = result["completedAt"]
    if not isinstance(date, str) or not date.endswith("Z"):
        raise ValueError("Invalid completion date")
    datetime.fromisoformat(date[:-1] + "+00:00")

    dass: dict[str, dict[str, Any]] = {}
    for name, bounds in BOUNDS.items():
        dimension = result["scores"]["dass21"][name]
        score = dimension["score"]
        if type(score) is not int or not 0 <= score <= 42 or score % 2:
            raise ValueError("Invalid DASS score")
        category = CATEGORIES[sum(score > limit for limit in bounds)]
        if dimension["category"] != category:
            raise ValueError("Invalid category")
        dass[name] = {"score": score, "category": category}

    total = result["scores"]["wemwbs"]["totalScore"]
    if type(total) is not int or not 14 <= total <= 70:
        raise ValueError("Invalid WEMWBS score")

    return {
        "completedAt": date,
        "scores": {"dass21": dass, "wemwbs": {"totalScore": total}},
        "interpretation": "Self-report screening and wellbeing scores, not a clinical diagnosis.",
    }


def _resolve_auth_and_audience(settings: "Settings | None") -> tuple[str, str, str]:
    supabase_base = (settings.supabase_url if settings else os.environ.get("SUPABASE_URL", "")).strip().rstrip("/")
    if not supabase_base:
        raise AssessmentUnavailable("ASSESSMENT_CONTEXT_UNAVAILABLE")
    parsed = urlsplit(supabase_base)
    if parsed.scheme != "https" or not parsed.hostname:
        raise AssessmentUnavailable("ASSESSMENT_CONTEXT_UNAVAILABLE")
    auth_url = f"{supabase_base}/auth/v1/user"
    host_parts = parsed.hostname.split(".")
    ref = host_parts[0] if len(host_parts) >= 3 and host_parts[1] == "supabase" else ""

    explicit_audience = (
        settings.wellbeing_chatbot_audience
        if settings
        else os.environ.get("WELLBEING_CHATBOT_AUDIENCE", "")
    ).strip()
    if explicit_audience:
        audience = explicit_audience
    elif ref:
        audience = f"wellbeing-chatbot-hosted-{ref}-v1"
    else:
        raise AssessmentUnavailable("ASSESSMENT_CONTEXT_UNAVAILABLE")

    key = (
        (settings.wellbeing_supabase_publishable_key or settings.supabase_publishable_key)
        if settings
        else (os.environ.get("WELLBEING_SUPABASE_PUBLISHABLE_KEY") or os.environ.get("SUPABASE_PUBLISHABLE_KEY", ""))
    ).strip()
    if not key or not key.startswith("sb_publishable_"):
        raise AssessmentUnavailable("ASSESSMENT_CONTEXT_UNAVAILABLE")

    return auth_url, audience, key


async def _verified_subject(
    token: str,
    auth_url: str,
    publishable_key: str,
    http_client: httpx.AsyncClient | None = None,
) -> str:
    if not isinstance(token, str) or not token.strip():
        raise AuthenticationRequired("AUTH_REQUIRED")
    try:
        headers = {"apikey": publishable_key, "Authorization": f"Bearer {token.strip()}"}
        if http_client is not None:
            response = await http_client.get(auth_url, headers=headers)
        else:
            async with httpx.AsyncClient(timeout=8.0, follow_redirects=False, trust_env=False) as client:
                response = await client.get(auth_url, headers=headers)
        if response.status_code in (401, 403):
            raise AuthenticationRequired("AUTH_REQUIRED")
        response.raise_for_status()
        user = response.json()
        if user.get("is_anonymous") or not user.get("email_confirmed_at") or user.get("aud") != "authenticated":
            raise AuthenticationRequired("AUTH_REQUIRED")
        return str(UUID(user["id"]))
    except AuthenticationRequired:
        raise
    except (httpx.HTTPError, ValueError, KeyError, TypeError, AttributeError):
        raise AssessmentUnavailable("ASSESSMENT_CONTEXT_UNAVAILABLE") from None


def _resolve_ca_path(raw_ca: str) -> str:
    if not raw_ca:
        return ""
    candidate = Path(raw_ca)
    if not candidate.is_absolute():
        candidate = ROOT / candidate
    return str(candidate)


def _psycopg_dsn(dsn: str) -> str:
    # DATABASE_URL memakai skema SQLAlchemy; psycopg hanya menerima postgresql://.
    prefix = "postgresql+psycopg://"
    return "postgresql://" + dsn[len(prefix):] if dsn.startswith(prefix) else dsn


def config_problem(settings: "Settings") -> str | None:
    """Alasan konfigurasi konteks asesmen belum siap, atau None bila siap.

    Dipakai saat startup dan /health. Pesannya tidak pernah memuat nilai rahasia.
    """
    try:
        _resolve_auth_and_audience(settings)
    except AssessmentUnavailable:
        return "SUPABASE_URL atau SUPABASE_PUBLISHABLE_KEY belum benar"
    if not re.fullmatch(r"[0-9a-fA-F]{64}", settings.wellbeing_chatbot_signer_key_hex.strip()):
        return "WELLBEING_CHATBOT_SIGNER_KEY_HEX harus 64 karakter hex"
    if not settings.wellbeing_chatbot_database_url.strip():
        return "WELLBEING_CHATBOT_DATABASE_URL belum diisi"
    ca_file = _resolve_ca_path(settings.wellbeing_chatbot_db_ca_file.strip())
    if not ca_file or not Path(ca_file).is_file():
        return "file WELLBEING_CHATBOT_DB_CA_FILE tidak ditemukan"
    return None


def _query_gateway_sync(
    actor: str,
    audience: str,
    key_hex: str,
    dsn: str,
    ca_file: str,
    connect_fn: Callable[..., Any] | None = None,
) -> dict[str, Any] | None:
    connector = connect_fn or psycopg.connect
    # Synchronous psycopg connection executed inside asyncio.to_thread so it works
    # reliably on both Windows ProactorEventLoop and Linux SelectorEventLoop.
    try:
        with connector(
            dsn,
            sslmode="verify-full",
            sslrootcert=ca_file,
            connect_timeout=8,
            autocommit=True,
            prepare_threshold=None,
            row_factory=dict_row,
        ) as conn:
            with conn.transaction():
                conn.execute("SET LOCAL statement_timeout = '10s'")
                conn.execute("SET LOCAL lock_timeout = '3s'")
                cursor = conn.execute(
                    """SELECT pg_backend_pid()::text AS pid,
                              pg_current_xact_id()::text AS txid,
                              floor(extract(epoch FROM clock_timestamp()))::bigint AS epoch,
                              session_user::text AS login"""
                )
                binding = cursor.fetchone()
                if not binding or binding["login"] != "chatbot_app":
                    raise ValueError("Invalid database runtime")
                iat = int(binding["epoch"])
                payload = json.dumps(
                    {
                        "aud": audience,
                        "sub": actor,
                        "selection": "LATEST_CONSENTED",
                        "recipient": "WELLBEING_CHATBOT_BACKEND",
                        "purpose": "PERSONAL_WELLBEING_SUPPORT",
                        "scope": "ASSESSMENT_RESULT_V1",
                        "pid": str(binding["pid"]),
                        "tx": str(binding["txid"]),
                        "iat": iat,
                        "exp": iat + 30,
                    },
                    separators=(",", ":"),
                    ensure_ascii=True,
                )
                payload_bytes = payload.encode("utf-8")
                if len(payload_bytes) > 2048:
                    raise ValueError("Payload too large")
                signature = hmac.new(bytes.fromhex(key_hex), payload_bytes, hashlib.sha256).hexdigest()
                cursor = conn.execute(
                    "SELECT wb_chatbot.read_latest_assessment_v1(%s::text, %s::text) AS result",
                    (payload, signature),
                )
                row = cursor.fetchone()
                if not row:
                    raise ValueError("Missing gateway row")
                context = _validate_and_minimize(row["result"], actor)
            # Transaction committed here (including access audit row) before returning.
            return context
    except psycopg.Error as exc:
        primary = getattr(getattr(exc, "diag", None), "message_primary", None)
        if exc.sqlstate == "42501" and primary == "CHATBOT_ACCESS_DENIED":
            return None
        raise AssessmentUnavailable("ASSESSMENT_CONTEXT_UNAVAILABLE") from None
    except (ValueError, KeyError, TypeError, AttributeError, OSError):
        raise AssessmentUnavailable("ASSESSMENT_CONTEXT_UNAVAILABLE") from None


async def read_assessment_context(
    access_token: str,
    *,
    settings: "Settings | None" = None,
    http_client: httpx.AsyncClient | None = None,
    connect_fn: Callable[..., Any] | None = None,
) -> dict[str, Any] | None:
    """Call per authenticated chatbot request. None means no usable authorized context.

    Never cache, log, or disclose the raw gateway response; return only after commit.
    """
    if not isinstance(access_token, str) or not access_token.strip():
        raise AuthenticationRequired("AUTH_REQUIRED")

    auth_url, audience, publishable_key = _resolve_auth_and_audience(settings)
    actor = await _verified_subject(access_token, auth_url, publishable_key, http_client=http_client)

    enabled = (
        settings.wellbeing_chatbot_context_enabled
        if settings is not None
        else os.environ.get("WELLBEING_CHATBOT_CONTEXT_ENABLED", "").lower() == "true"
    )
    if not enabled:
        return None

    key_hex = (
        settings.wellbeing_chatbot_signer_key_hex
        if settings is not None
        else os.environ.get("WELLBEING_CHATBOT_SIGNER_KEY_HEX", "")
    ).strip()
    dsn = _psycopg_dsn((
        settings.wellbeing_chatbot_database_url
        if settings is not None
        else os.environ.get("WELLBEING_CHATBOT_DATABASE_URL", "")
    ).strip())
    raw_ca = (
        settings.wellbeing_chatbot_db_ca_file
        if settings is not None
        else os.environ.get("WELLBEING_CHATBOT_DB_CA_FILE", "")
    ).strip()
    ca_file = _resolve_ca_path(raw_ca)

    if not re.fullmatch(r"[0-9a-fA-F]{64}", key_hex) or not dsn or not ca_file or not Path(ca_file).is_file():
        raise AssessmentUnavailable("ASSESSMENT_CONTEXT_UNAVAILABLE")

    return await asyncio.to_thread(_query_gateway_sync, actor, audience, key_hex, dsn, ca_file, connect_fn)


def format_assessment_context(context: dict[str, Any] | None) -> str:
    """Formats validated assessment context for transient in-memory prompt injection only."""
    if not context:
        return ""
    scores = context["scores"]
    dass = scores["dass21"]
    wemwbs_total = scores["wemwbs"]["totalScore"]
    dep = dass["depression"]
    anx = dass["anxiety"]
    str_ = dass["stress"]
    completed_date = context["completedAt"][:10]
    return (
        "KONTEKS ASESMEN MANDIRI TERBARU PENGGUNA (dibagikan atas izin aktif pengguna):\n"
        f"- Tanggal selesai pengisian di website: {completed_date}\n"
        f"- DASS-21 Subskala Depresi: skor {dep['score']}/42 (kategori skrining: {CATEGORY_LABELS_ID[dep['category']]})\n"
        f"- DASS-21 Subskala Kecemasan: skor {anx['score']}/42 (kategori skrining: {CATEGORY_LABELS_ID[anx['category']]})\n"
        f"- DASS-21 Subskala Stres: skor {str_['score']}/42 (kategori skrining: {CATEGORY_LABELS_ID[str_['category']]})\n"
        f"- WEMWBS Kesejahteraan Mental: skor total {wemwbs_total}/70 (tanpa kategori diagnostik)\n"
        "- Catatan wajib: Angka di atas adalah hasil skrining mandiri (self-report), BUKAN diagnosis klinis."
    )
