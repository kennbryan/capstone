"""Pembungkus tipis untuk OpenAI. Pipeline hanya bergantung pada kelas ini,
sehingga penyedia model dapat diganti atau dipalsukan saat pengujian."""

import hashlib
import logging
import re
from typing import TypeVar

import numpy as np
from openai import AsyncOpenAI
from pydantic import BaseModel

from .config import Settings
from .safety.lexicon import scan

log = logging.getLogger(__name__)
T = TypeVar("T", bound=BaseModel)

_PLACEHOLDER_KEYS = {"", "sk-...", "sk-your-key", "your-api-key"}


def has_real_openai_key(raw_key: str) -> bool:
    cleaned = raw_key.strip()
    return bool(cleaned) and cleaned not in _PLACEHOLDER_KEYS and len(cleaned) > 12


def make_llm_client(settings: Settings) -> "LLMClient | OfflineDevLLMClient":
    mode = settings.offline_dev_llm.strip().lower()
    use_offline = mode == "true" or (mode == "auto" and not has_real_openai_key(settings.openai_api_key))
    if use_offline:
        log.warning(
            "OFFLINE_DEV_LLM aktif: menggunakan simulator LLM lokal (tanpa panggilan OpenAI). "
            "Isi OPENAI_API_KEY asli di chatbot/.env untuk beralih otomatis ke model OpenAI penuh."
        )
        return OfflineDevLLMClient(settings)
    return LLMClient(settings)


class LLMClient:
    is_offline_dev = False

    def __init__(self, settings: Settings):
        self.settings = settings
        self._client = AsyncOpenAI(api_key=settings.openai_api_key, timeout=30.0, max_retries=2)

    async def structured(
        self,
        schema: type[T],
        system: str,
        messages: list[dict],
        *,
        model: str | None = None,
        reasoning_effort: str | None = None,
    ) -> T:
        """Memanggil model dan mem-parse keluaran ke skema Pydantic (structured output)."""
        model = model or self.settings.chat_model
        kwargs = {}
        effort = reasoning_effort or self.settings.chat_reasoning_effort
        if effort and model.startswith(("gpt-5", "o")):
            kwargs["reasoning_effort"] = effort
        completion = await self._client.chat.completions.parse(
            model=model,
            messages=[{"role": "system", "content": system}, *messages],
            response_format=schema,
            **kwargs,
        )
        message = completion.choices[0].message
        if message.parsed is None:
            raise RuntimeError(f"Model menolak atau gagal mengikuti skema: {message.refusal!r}")
        return message.parsed

    async def embed(self, texts: list[str]) -> np.ndarray:
        vectors = []
        for start in range(0, len(texts), 96):
            batch = texts[start : start + 96]
            response = await self._client.embeddings.create(
                model=self.settings.embedding_model, input=batch
            )
            vectors.extend(item.embedding for item in response.data)
        matrix = np.asarray(vectors, dtype=np.float32)
        return matrix / np.linalg.norm(matrix, axis=1, keepdims=True)

    async def moderate(self, text: str) -> dict:
        response = await self._client.moderations.create(
            model=self.settings.moderation_model, input=text
        )
        result = response.results[0]
        return {
            "flagged": result.flagged,
            "categories": result.categories.model_dump(by_alias=True),
            "scores": result.category_scores.model_dump(by_alias=True),
        }


class OfflineDevLLMClient:
    """Simulator LLM lokal berbahasa Indonesia untuk uji integrasi tanpa kuota OpenAI."""

    is_offline_dev = True
    _DIM = 256

    def __init__(self, settings: Settings):
        self.settings = settings

    async def embed(self, texts: list[str]) -> np.ndarray:
        matrix = np.zeros((len(texts), self._DIM), dtype=np.float32)
        for row_idx, text in enumerate(texts):
            tokens = re.findall(r"[a-z0-9]{2,}", text.lower())
            if not tokens:
                matrix[row_idx, 0] = 1.0
                continue
            for token in tokens:
                digest = hashlib.blake2b(token.encode("utf-8"), digest_size=4).digest()
                bucket = int.from_bytes(digest[:2], "little") % self._DIM
                sign = 1.0 if (digest[2] & 1) == 0 else -1.0
                matrix[row_idx, bucket] += sign
            norm = float(np.linalg.norm(matrix[row_idx]))
            if norm > 0:
                matrix[row_idx] /= norm
            else:
                matrix[row_idx, 0] = 1.0
        return matrix

    async def moderate(self, text: str) -> dict:
        return {"flagged": False, "categories": {}, "scores": {}}

    async def structured(
        self,
        schema: type[T],
        system: str,
        messages: list[dict],
        *,
        model: str | None = None,
        reasoning_effort: str | None = None,
    ) -> T:
        last_content = messages[-1]["content"] if messages else ""
        name = schema.__name__

        if name == "TriageOutput":
            raw_msg = last_content.split("Pesan terbaru pengguna:\n")[-1].strip()
            low = raw_msg.lower()
            lex = scan(raw_msg)
            subject = (
                "other"
                if any(w in low for w in ("temanku", "sahabatku", "adikku", "kakakku", "teman saya"))
                else "self"
            )
            if any(w in low for w in ("rapor", "asesmen", "skor", "hasil tes", "dass", "wemwbs")):
                intent = "report_request"
            elif any(w in low for w in ("psikolog", "konselor", "konseling")):
                intent = "psychologist_request"
            elif any(w in low for w in ("obat", "dosis", "resep", "diagnosis", "diagnosa")):
                intent = "medical_request"
            elif any(w in low for w in ("napas", "latihan", "grounding", "relaksasi", "tenangin")):
                intent = "activity_request"
            elif len(low.split()) <= 4 and any(w in low for w in ("halo", "hai", "pagi", "siang", "sore", "malam")):
                intent = "greeting"
            else:
                intent = "emotional_support"
            return schema.model_validate(
                {"risk_level": lex.level, "subject": subject, "intent": intent, "rationale": "offline-dev"}
            )

        if name == "ChatOutput":
            doc_ids = re.findall(r"^\[([a-z0-9_-]+)\]\s", system, flags=re.MULTILINE)
            used_sources = doc_ids[:1]
            low = last_content.lower()

            if "MODERATE_RISK" in system or "kemungkinan risiko" in system:
                return schema.model_validate(
                    {
                        "reply": (
                            "Terima kasih sudah jujur bercerita ke aku. Kedengarannya beban yang kamu rasakan "
                            "sedang cukup berat, dan kamu tidak harus menanggungnya sendirian. Boleh aku tahu "
                            "apakah saat ini terlintas pikiran untuk menyakiti diri? Ada psikolog MSU dan layanan "
                            "bantuan di bawah yang siap menemanimu."
                        ),
                        "used_source_ids": [],
                        "suggested_activity_ids": [],
                        "suggest_psychologist": True,
                    }
                )

            if "KONTEKS ASESMEN MANDIRI TERBARU PENGGUNA" in system and any(
                w in low for w in ("rapor", "asesmen", "skor", "hasil")
            ):
                return schema.model_validate(
                    {
                        "reply": (
                            "Berdasarkan hasil kuesioner mandiri terbarumu yang sudah kamu izinkan dari website, "
                            "gambaran skornya dapat kita jadikan bahan refleksi awal dan bukan diagnosis klinis. "
                            "Kalau ada bagian yang terasa cukup membebani belakangan ini, mau kita bahas pelan-pelan "
                            "atau disiapkan untuk diskusi bersama psikolog?"
                        ),
                        "used_source_ids": used_sources,
                        "suggested_activity_ids": ["napas-lambat"],
                        "suggest_psychologist": False,
                    }
                )

            if any(w in low for w in ("psikolog", "konselor", "konseling")):
                return schema.model_validate(
                    {
                        "reply": (
                            "Tentu, berdiskusi langsung dengan psikolog MSU bisa sangat membantu supaya kamu "
                            "mendapat pendampingan yang tepat. Kamu bisa menekan tombol di bawah untuk membuat "
                            "draft ringkasan percakapan atau langsung menghubungi psikolog."
                        ),
                        "used_source_ids": [],
                        "suggested_activity_ids": [],
                        "suggest_psychologist": True,
                    }
                )

            return schema.model_validate(
                {
                    "reply": (
                        "Terima kasih sudah mau cerita ke aku. Wajar banget merasa lelah atau kewalahan "
                        "saat banyak tuntutan yang berjalan bersamaan. Kalau kamu mau, kita bisa coba jeda "
                        "napas pelan sebentar, atau ceritakan bagian mana yang paling terasa berat hari ini?"
                    ),
                    "used_source_ids": used_sources,
                    "suggested_activity_ids": ["napas-lambat"],
                    "suggest_psychologist": False,
                }
            )

        if name == "MemoryUpdate":
            ops = []
            match = re.search(r"panggil\s+aku\s+([A-Za-z]{2,20})", last_content, flags=re.IGNORECASE)
            if match:
                ops.append({"action": "add", "id": None, "category": "identitas", "content": f"Dipanggil {match.group(1)}"})
            return schema.model_validate(
                {
                    "operations": ops,
                    "session_summary": "Pengguna berbagi cerita seputar keseharian dan kesejahteraan diri.",
                }
            )

        if name == "SummaryDraft":
            return schema.model_validate(
                {
                    "ringkasan": (
                        "Aku sedang merasa cukup kewalahan dengan kesibukan akhir-akhir ini dan ingin "
                        "bercerita lebih lanjut bersama psikolog untuk menata langkah yang lebih tenang."
                    ),
                    "topik_utama": ["Beban aktivitas harian", "Pengelolaan stres"],
                    "yang_sudah_dicoba": ["Bercerita di asisten pendamping"],
                    "harapan": "Mendapat ruang diskusi dan arahan yang sesuai.",
                }
            )

        raise RuntimeError(f"Skema tidak dikenali pada OfflineDevLLMClient: {name}")
