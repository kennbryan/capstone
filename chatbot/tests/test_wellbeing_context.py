import hashlib
import hmac
import json
from types import SimpleNamespace

import httpx
import psycopg
import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select

from app.config import get_settings
from app.db import Message, UserMemory
from app.safety.triage import TriageOutput
from app.supabase_auth import SupabaseVerifier
from app.wellbeing_context import (
    AssessmentUnavailable,
    AuthenticationRequired,
    read_assessment_context,
)

USER_ID = "11111111-1111-4111-8111-111111111111"
SESSION_ID = "22222222-2222-4222-8222-222222222222"
REPORT_ID = "33333333-3333-4333-8333-333333333333"
PUB_KEY = "sb_publishable_test_key"
SIGNER_HEX = "ab" * 32


def _valid_gateway_row(subject: str = USER_ID, report_status: str = "PENDING") -> dict:
    return {
        "schemaVersion": "1",
        "subjectUserId": subject,
        "assessmentSessionId": SESSION_ID,
        "completedAt": "2026-11-30T10:00:00.000Z",
        "scores": {
            "dass21": {
                "depression": {"score": 8, "category": "NORMAL"},
                "anxiety": {"score": 10, "category": "MODERATE"},
                "stress": {"score": 18, "category": "MILD"},
            },
            "wemwbs": {"totalScore": 49},
        },
        "report": {"reportId": REPORT_ID, "status": report_status},
    }


def _auth_transport(status: int = 200, confirmed: bool = True, role: str = "PARTICIPANT"):
    def handler(req: httpx.Request) -> httpx.Response:
        if req.url.path == "/auth/v1/user":
            if status != 200:
                return httpx.Response(status, json={"code": "bad_jwt"})
            return httpx.Response(
                200,
                json={
                    "id": USER_ID,
                    "aud": "authenticated",
                    "is_anonymous": False,
                    "email_confirmed_at": "2026-11-01T00:00:00Z" if confirmed else None,
                },
            )
        if req.url.path == "/rest/v1/users":
            return httpx.Response(200, json=[{"id": USER_ID, "role": role, "is_active": True}])
        raise AssertionError(req.url)

    return httpx.MockTransport(handler)


class _FakeConn:
    def __init__(self, result_row: dict | None = None, *, login: str = "chatbot_app",
                 deny: bool = False, fail_commit: bool = False):
        self.result_row = result_row if result_row is not None else _valid_gateway_row()
        self.login = login
        self.deny = deny
        self.fail_commit = fail_commit
        self.committed = False
        self.queries: list[tuple[str, tuple | None]] = []

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc, tb):
        return False

    def transaction(self):
        conn = self

        class _Tx:
            def __enter__(self_tx):
                return self_tx

            def __exit__(self_tx, exc_type, exc, tb):
                if exc_type is None:
                    if conn.fail_commit:
                        raise psycopg.OperationalError("commit failed")
                    conn.committed = True
                return False

        return _Tx()

    def execute(self, sql: str, params: tuple | None = None):
        self.queries.append((sql, params))
        if "pg_backend_pid()" in sql:
            return SimpleNamespace(
                fetchone=lambda: {"pid": "4242", "txid": "99999", "epoch": 1796194800, "login": self.login}
            )
        if "wb_chatbot.read_latest_assessment_v1" in sql:
            if self.deny:
                class _Denied(psycopg.errors.InsufficientPrivilege):
                    @property
                    def diag(self):
                        return SimpleNamespace(message_primary="CHATBOT_ACCESS_DENIED")

                raise _Denied("CHATBOT_ACCESS_DENIED")
            return SimpleNamespace(fetchone=lambda: {"result": self.result_row})
        return SimpleNamespace(fetchone=lambda: None)


async def test_stage10f_signs_exact_transaction_bound_payload_and_commits(settings):
    cfg = settings.model_copy(
        update={
            "supabase_url": "https://syntheticprojectref0.supabase.co",
            "supabase_publishable_key": PUB_KEY,
            "wellbeing_chatbot_context_enabled": True,
            "wellbeing_chatbot_database_url": "postgresql://chatbot_app.syntheticprojectref0:pw@pooler:5432/postgres",
            "wellbeing_chatbot_db_ca_file": "certs/supabase-prod-ca-2021.crt",
            "wellbeing_chatbot_signer_key_hex": SIGNER_HEX,
        }
    )
    fake_conn = _FakeConn()
    captured_kwargs = {}

    def connect_fn(dsn, **kwargs):
        captured_kwargs.update(kwargs)
        return fake_conn

    async with httpx.AsyncClient(transport=_auth_transport()) as http_client:
        ctx = await read_assessment_context("valid-jwt", settings=cfg, http_client=http_client, connect_fn=connect_fn)

    assert fake_conn.committed is True
    assert captured_kwargs["sslmode"] == "verify-full"
    assert captured_kwargs["prepare_threshold"] is None
    assert ctx == {
        "completedAt": "2026-11-30T10:00:00.000Z",
        "scores": {
            "dass21": {
                "depression": {"score": 8, "category": "NORMAL"},
                "anxiety": {"score": 10, "category": "MODERATE"},
                "stress": {"score": 18, "category": "MILD"},
            },
            "wemwbs": {"totalScore": 49},
        },
        "interpretation": "Self-report screening and wellbeing scores, not a clinical diagnosis.",
    }
    # Verify internal IDs are stripped and HMAC matches exact UTF-8 payload bytes.
    assert "assessmentSessionId" not in json.dumps(ctx)
    assert "reportId" not in json.dumps(ctx)
    gateway_call = [q for q in fake_conn.queries if "read_latest_assessment_v1" in q[0]][0]
    payload_text, sig_hex = gateway_call[1]
    expected_sig = hmac.new(bytes.fromhex(SIGNER_HEX), payload_text.encode("utf-8"), hashlib.sha256).hexdigest()
    assert sig_hex == expected_sig
    claims = json.loads(payload_text)
    assert claims == {
        "aud": "wellbeing-chatbot-hosted-syntheticprojectref0-v1",
        "sub": USER_ID,
        "selection": "LATEST_CONSENTED",
        "recipient": "WELLBEING_CHATBOT_BACKEND",
        "purpose": "PERSONAL_WELLBEING_SUPPORT",
        "scope": "ASSESSMENT_RESULT_V1",
        "pid": "4242",
        "tx": "99999",
        "iat": 1796194800,
        "exp": 1796194830,
    }


async def test_stage10f_access_denied_returns_none_and_commit_failure_discards_result(settings):
    cfg = settings.model_copy(
        update={
            "supabase_url": "https://syntheticprojectref0.supabase.co",
            "supabase_publishable_key": PUB_KEY,
            "wellbeing_chatbot_context_enabled": True,
            "wellbeing_chatbot_database_url": "postgresql://chatbot_app:pw@pooler:5432/postgres",
            "wellbeing_chatbot_db_ca_file": "certs/supabase-prod-ca-2021.crt",
            "wellbeing_chatbot_signer_key_hex": SIGNER_HEX,
        }
    )
    async with httpx.AsyncClient(transport=_auth_transport()) as http_client:
        denied = await read_assessment_context(
            "valid-jwt", settings=cfg, http_client=http_client, connect_fn=lambda *a, **kw: _FakeConn(deny=True)
        )
        assert denied is None

        with pytest.raises(AssessmentUnavailable):
            await read_assessment_context(
                "valid-jwt",
                settings=cfg,
                http_client=http_client,
                connect_fn=lambda *a, **kw: _FakeConn(fail_commit=True),
            )

        # Wrong DB role (e.g. postgres instead of chatbot_app) must fail closed.
        with pytest.raises(AssessmentUnavailable):
            await read_assessment_context(
                "valid-jwt",
                settings=cfg,
                http_client=http_client,
                connect_fn=lambda *a, **kw: _FakeConn(login="postgres"),
            )


async def test_stage10f_rejects_unconfirmed_user_and_invalid_scores(settings):
    cfg = settings.model_copy(
        update={
            "supabase_url": "https://syntheticprojectref0.supabase.co",
            "supabase_publishable_key": PUB_KEY,
            "wellbeing_chatbot_context_enabled": True,
            "wellbeing_chatbot_database_url": "postgresql://chatbot_app:pw@pooler:5432/postgres",
            "wellbeing_chatbot_db_ca_file": "certs/supabase-prod-ca-2021.crt",
            "wellbeing_chatbot_signer_key_hex": SIGNER_HEX,
        }
    )
    async with httpx.AsyncClient(transport=_auth_transport(confirmed=False)) as unconfirmed_http:
        with pytest.raises(AuthenticationRequired):
            await read_assessment_context("unconfirmed-jwt", settings=cfg, http_client=unconfirmed_http)

    bad_row = _valid_gateway_row()
    bad_row["scores"]["dass21"]["depression"]["score"] = 7  # odd DASS score is invalid
    async with httpx.AsyncClient(transport=_auth_transport()) as ok_http:
        with pytest.raises(AssessmentUnavailable):
            await read_assessment_context(
                "valid-jwt", settings=cfg, http_client=ok_http, connect_fn=lambda *a, **kw: _FakeConn(bad_row)
            )


def test_mobile_chat_injects_consented_report_without_persisting_scores_and_respects_toggle(
    pipeline, fake_llm, monkeypatch
):
    from app.main import app

    cfg = pipeline.settings.model_copy(
        update={
            "supabase_url": "https://syntheticprojectref0.supabase.co",
            "supabase_publishable_key": PUB_KEY,
            "mobile_demo_tokens": False,
            "wellbeing_chatbot_context_enabled": True,
            "wellbeing_chatbot_database_url": "postgresql://chatbot_app:pw@pooler:5432/postgres",
            "wellbeing_chatbot_db_ca_file": "certs/supabase-prod-ca-2021.crt",
            "wellbeing_chatbot_signer_key_hex": SIGNER_HEX,
        }
    )
    monkeypatch.setattr("app.mobile_api.get_settings", lambda: cfg)

    calls = 0

    async def fake_reader(token, **kwargs):
        nonlocal calls
        calls += 1
        return {
            "completedAt": "2026-11-30T10:00:00.000Z",
            "scores": {
                "dass21": {
                    "depression": {"score": 8, "category": "NORMAL"},
                    "anxiety": {"score": 10, "category": "MODERATE"},
                    "stress": {"score": 18, "category": "MILD"},
                },
                "wemwbs": {"totalScore": 49},
            },
            "interpretation": "Self-report screening and wellbeing scores, not a clinical diagnosis.",
        }

    monkeypatch.setattr("app.mobile_api.read_assessment_context", fake_reader)
    fake_llm.triage_override = TriageOutput(
        risk_level="low", subject="self", intent="report_request", rationale="tanya hasil asesmen"
    )
    fake_llm.chat_reply = (
        "Dari hasil pengisian kuesioner mandirimu tanggal 2026-11-30, gambaran kesejahteraannya ada di 49/70 "
        "dan ini bukan diagnosis klinis. Mau kita bahas pelan-pelan?"
    )

    transport = _auth_transport()
    http_client = httpx.AsyncClient(transport=transport)
    app.state.pipeline = pipeline
    app.state.http_client = http_client
    app.state.verifier = SupabaseVerifier(cfg.supabase_url, cfg.supabase_publishable_key, http_client)
    try:
        with TestClient(app) as client:
            # 1. With allowReportContext=True: context is read, injected in memory, and open_report action included.
            res = client.post(
                "/chatbot/messages",
                headers={"Authorization": "Bearer real-user-jwt"},
                json={"text": "Gimana hasil asesmen terbaruku?", "allowReportContext": True},
            )
            assert res.status_code == 200
            body = res.json()
            assert calls == 1
            assert "KONTEKS ASESMEN MANDIRI TERBARU PENGGUNA" in fake_llm.last_chat_system
            assert "WEMWBS Kesejahteraan Mental: skor total 49/70" in fake_llm.last_chat_system
            assert any(a["type"] == "open_report" for a in body["actions"])

            # 2. With allowReportContext=False (user disabled mobile privacy toggle): reader is NOT called!
            fake_llm.last_chat_system = ""
            res_off = client.post(
                "/chatbot/messages",
                headers={"Authorization": "Bearer real-user-jwt"},
                json={"text": "Gimana hasil asesmen terbaruku?", "allowReportContext": False},
            )
            assert res_off.status_code == 200
            assert calls == 1  # unchanged!
            assert fake_llm.last_chat_system == ""  # routed to static report_request template

            # 3. Verify raw context block was NEVER persisted in messages or user_memories.
            with pipeline.db() as db:
                msgs = db.scalars(select(Message)).all()
                mems = db.scalars(select(UserMemory)).all()
                assert all("KONTEKS ASESMEN MANDIRI" not in m.content for m in msgs)
                assert mems == []
    finally:
        app.state.pipeline = None
        app.state.verifier = None
        app.state.http_client = None
        get_settings.cache_clear()


def _ready_cfg(settings, **overrides):
    values = {
        "supabase_url": "https://syntheticprojectref0.supabase.co",
        "supabase_publishable_key": PUB_KEY,
        "wellbeing_chatbot_context_enabled": True,
        "wellbeing_chatbot_database_url": "postgresql://chatbot_app:secret-pw@pooler:5432/postgres",
        "wellbeing_chatbot_db_ca_file": "certs/supabase-prod-ca-2021.crt",
        "wellbeing_chatbot_signer_key_hex": SIGNER_HEX,
    }
    values.update(overrides)
    return settings.model_copy(update=values)


def test_config_problem_reports_missing_parts_without_secrets(settings):
    from app.main import assessment_context_status
    from app.wellbeing_context import config_problem

    assert config_problem(_ready_cfg(settings)) is None
    assert assessment_context_status(_ready_cfg(settings)) == "ready"
    assert assessment_context_status(_ready_cfg(settings, wellbeing_chatbot_context_enabled=False)) == "disabled"

    broken = [
        _ready_cfg(settings, supabase_url="http://localhost:54321"),
        _ready_cfg(settings, wellbeing_chatbot_signer_key_hex="abc"),
        _ready_cfg(settings, wellbeing_chatbot_database_url=""),
        _ready_cfg(settings, wellbeing_chatbot_db_ca_file="certs/tidak-ada.crt"),
    ]
    for cfg in broken:
        problem = config_problem(cfg)
        assert problem
        assert "secret-pw" not in problem and SIGNER_HEX not in problem
        assert assessment_context_status(cfg) == "misconfigured"


async def test_sqlalchemy_style_dsn_is_accepted(settings):
    cfg = _ready_cfg(
        settings, wellbeing_chatbot_database_url="postgresql+psycopg://chatbot_app:pw@pooler:5432/postgres"
    )
    seen = []

    def connect_fn(dsn, **kwargs):
        seen.append(dsn)
        return _FakeConn()

    async with httpx.AsyncClient(transport=_auth_transport()) as http_client:
        ctx = await read_assessment_context("valid-jwt", settings=cfg, http_client=http_client, connect_fn=connect_fn)
    assert ctx is not None
    assert seen == ["postgresql://chatbot_app:pw@pooler:5432/postgres"]


def test_mobile_chat_continues_without_context_when_gateway_unavailable(pipeline, fake_llm, monkeypatch):
    from app.main import app

    cfg = _ready_cfg(pipeline.settings, mobile_demo_tokens=False)
    monkeypatch.setattr("app.mobile_api.get_settings", lambda: cfg)

    async def failing_reader(token, **kwargs):
        raise AssessmentUnavailable("ASSESSMENT_CONTEXT_UNAVAILABLE")

    monkeypatch.setattr("app.mobile_api.read_assessment_context", failing_reader)
    http_client = httpx.AsyncClient(transport=_auth_transport())
    app.state.pipeline = pipeline
    app.state.http_client = http_client
    app.state.verifier = SupabaseVerifier(cfg.supabase_url, cfg.supabase_publishable_key, http_client)
    try:
        with TestClient(app) as client:
            res = client.post(
                "/chatbot/messages",
                headers={"Authorization": "Bearer real-user-jwt"},
                json={"text": "Aku lagi capek banget minggu ini", "allowReportContext": True},
            )
        assert res.status_code == 200
        assert res.json()["text"]
        assert "KONTEKS ASESMEN MANDIRI TERBARU PENGGUNA" not in fake_llm.last_chat_system
        assert "KONTEKS ASESMEN TEROTORISASI TERSEDIA" not in fake_llm.last_chat_system
    finally:
        app.state.pipeline = None
        app.state.verifier = None
        app.state.http_client = None
        get_settings.cache_clear()
