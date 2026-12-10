"""Run from backend/: python -m uvicorn app.main:app --port 8001."""

import os
import re
from contextlib import asynccontextmanager
from typing import Annotated

import httpx
from fastapi import Depends, FastAPI, Query, Request
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from .auth import ApiError, MESSAGES, ProfileService, unauthorized
from .chat_gateway import (
    CHAT_TIMEOUT_SECONDS, ChatGateway, ChatHistoryMessageResponse, ChatMessageInput,
    ChatMessageResponse, MemoryItemResponse, SummaryDraftResponse,
)
from .config import BACKEND_DIR, Settings, load_settings
from .checkins import CheckInInput, CheckInRange, CheckInResponse, CheckInService
from .consents import ConsentInput, ConsentResponse, ConsentService
from .request_limits import JsonBodyLimit
from .schemas import ErrorResponse, MeResponse, RemoteConfigResponse

bearer = HTTPBearer(auto_error=False)
PRIVATE_HEADERS = {"Cache-Control": "private, no-store, max-age=0", "Pragma": "no-cache"}


def access_token(
    request: Request,
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(bearer)],
) -> str:
    if (
        credentials is None
        or len(request.headers.getlist("authorization")) != 1
        or len(credentials.credentials) > 8192
        or re.fullmatch(r"[A-Za-z0-9._~-]+", credentials.credentials) is None
    ):
        raise unauthorized()
    return credentials.credentials


def profile_service(request: Request) -> ProfileService:
    return request.app.state.profile_service


def checkin_service(request: Request) -> CheckInService:
    return request.app.state.checkin_service


def consent_service(request: Request) -> ConsentService:
    return request.app.state.consent_service


def chat_gateway(request: Request) -> ChatGateway:
    return request.app.state.chat_gateway


def _local_web_cors_enabled(settings: Settings | None) -> bool:
    if settings is not None:
        return settings.local_web_cors
    env_val = os.environ.get("LOCAL_WEB_CORS")
    if env_val is not None:
        return env_val.strip().lower() == "true"
    env_path = BACKEND_DIR / ".env"
    if not env_path.is_file():
        return False
    try:
        for line in env_path.read_text(encoding="utf-8").splitlines():
            stripped = line.strip()
            if stripped.startswith("LOCAL_WEB_CORS="):
                return stripped.split("=", 1)[1].strip().strip("\"'").lower() == "true"
    except OSError:
        return False
    return False


def create_app(
    settings: Settings | None = None,
    *,
    transport: httpx.AsyncBaseTransport | None = None,
) -> FastAPI:
    @asynccontextmanager
    async def lifespan(application: FastAPI):
        configured = settings if settings is not None else load_settings()
        async with httpx.AsyncClient(
            timeout=httpx.Timeout(5.0),
            follow_redirects=False,
            trust_env=False,
            limits=httpx.Limits(max_connections=20, max_keepalive_connections=10),
            transport=transport,
        ) as client, httpx.AsyncClient(
            timeout=httpx.Timeout(CHAT_TIMEOUT_SECONDS, connect=3.0, pool=2.0),
            follow_redirects=False,
            trust_env=False,
            limits=httpx.Limits(max_connections=10, max_keepalive_connections=5),
            transport=transport,
        ) as chatbot_client:
            application.state.profile_service = ProfileService(configured, client)
            application.state.checkin_service = CheckInService(
                configured, client, application.state.profile_service,
            )
            application.state.consent_service = ConsentService(
                configured, client, application.state.profile_service,
            )
            application.state.chat_gateway = ChatGateway(
                configured, chatbot_client, application.state.profile_service,
            )
            application.state.remote_config = RemoteConfigResponse(
                assessmentWebsiteUrl=configured.assessment_website_url,
                whatsappNumber=configured.psychologist_whatsapp_number,
                crisisContacts=configured.parsed_crisis_contacts,
                consentVersion=configured.consent_version,
            )
            yield

    application = FastAPI(title="MSU Well-being Backend", version="0.3.0", lifespan=lifespan)
    application.add_middleware(JsonBodyLimit)
    if _local_web_cors_enabled(settings):
        application.add_middleware(
            CORSMiddleware,
            allow_origin_regex=r"^http://(localhost|127\.0\.0\.1)(:\d+)?$",
            allow_methods=["GET", "POST", "PUT", "DELETE"],
            allow_headers=["Authorization", "Content-Type"],
            allow_credentials=False,
            expose_headers=["WWW-Authenticate", "Retry-After"],
        )

    @application.middleware("http")
    async def private_response(request: Request, call_next):
        response = await call_next(request)
        response.headers.update(PRIVATE_HEADERS)
        return response

    @application.exception_handler(ApiError)
    async def api_error_handler(request: Request, error: ApiError):
        headers = dict(PRIVATE_HEADERS)
        if error.status_code == 401:
            headers["WWW-Authenticate"] = "Bearer"
        if error.status_code == 503:
            headers["Retry-After"] = "5"
        return JSONResponse(
            status_code=error.status_code,
            content={"error": error.code, "message": MESSAGES[error.code]},
            headers=headers,
        )

    @application.exception_handler(RequestValidationError)
    async def validation_error_handler(request: Request, error: RequestValidationError):
        # Default FastAPI validation details may echo a private note or token.
        return JSONResponse(
            status_code=422,
            content={"error": "VALIDATION_ERROR", "message": MESSAGES["VALIDATION_ERROR"]},
            headers=PRIVATE_HEADERS,
        )

    @application.get(
        "/health",
        responses={422: {"model": ErrorResponse}},
        summary="Pemeriksaan kesiapan layanan backend",
    )
    async def health(request: Request) -> dict[str, str]:
        if request.query_params:
            raise ApiError(422, "VALIDATION_ERROR")
        return {"status": "ok"}

    @application.get(
        "/config",
        response_model=RemoteConfigResponse,
        responses={422: {"model": ErrorResponse}},
        summary="Konfigurasi publik aplikasi pendamping",
    )
    async def remote_config(request: Request) -> RemoteConfigResponse:
        if request.query_params:
            raise ApiError(422, "VALIDATION_ERROR")
        return request.app.state.remote_config

    @application.get(
        "/me",
        response_model=MeResponse,
        responses={code: {"model": ErrorResponse} for code in (401, 403, 503)},
        summary="Profil pengguna terverifikasi",
    )
    async def me(
        token: Annotated[str, Depends(access_token)],
        service: Annotated[ProfileService, Depends(profile_service)],
    ) -> MeResponse:
        return await service.me(token)

    checkin_errors = {code: {"model": ErrorResponse} for code in (401, 403, 422, 503)}

    @application.get(
        "/checkins", response_model=list[CheckInResponse], response_model_exclude_none=True,
        responses=checkin_errors, summary="Riwayat check-in pengguna sendiri",
        description="Rentang tanggal YYYY-MM-DD inklusif, maksimal 366 hari. Urutan tanggal menaik.",
    )
    async def list_checkins(
        request: Request,
        period: Annotated[CheckInRange, Query()],
        token: Annotated[str, Depends(access_token)],
        service: Annotated[CheckInService, Depends(checkin_service)],
    ) -> list[CheckInResponse]:
        keys = [key for key, _ in request.query_params.multi_items()]
        if len(keys) != len(set(keys)):
            raise ApiError(422, "VALIDATION_ERROR")
        return await service.list(token, period)

    @application.post(
        "/checkins", response_model=CheckInResponse, response_model_exclude_none=True,
        responses={**checkin_errors, **{code: {"model": ErrorResponse} for code in (408, 413, 415)}},
        summary="Simpan atau ganti check-in pengguna sendiri",
        description="Selalu 200 saat berhasil. Tanggal yang sama mengganti mood dan catatan. "
                    "Catatan tidak dikirim/null/kosong menghapus catatan sebelumnya; maksimal 200 karakter.",
    )
    async def save_checkin(
        request: Request,
        body: CheckInInput,
        token: Annotated[str, Depends(access_token)],
        service: Annotated[CheckInService, Depends(checkin_service)],
    ) -> CheckInResponse:
        if request.query_params:
            raise ApiError(422, "VALIDATION_ERROR")
        return await service.save(token, body)

    consent_errors = {code: {"model": ErrorResponse} for code in (401, 403, 422, 503)}

    @application.get(
        "/consents",
        response_model=list[ConsentResponse],
        responses=consent_errors,
        summary="Riwayat persetujuan pengguna sendiri",
    )
    async def list_consents(
        request: Request,
        token: Annotated[str, Depends(access_token)],
        service: Annotated[ConsentService, Depends(consent_service)],
    ) -> list[ConsentResponse]:
        if request.query_params:
            raise ApiError(422, "VALIDATION_ERROR")
        return await service.list(token)

    @application.put(
        "/consents",
        response_model=ConsentResponse,
        responses={**consent_errors, **{code: {"model": ErrorResponse} for code in (408, 413, 415)}},
        summary="Simpan catatan persetujuan pengguna sendiri",
    )
    async def record_consent(
        request: Request,
        body: ConsentInput,
        token: Annotated[str, Depends(access_token)],
        service: Annotated[ConsentService, Depends(consent_service)],
    ) -> ConsentResponse:
        if request.query_params:
            raise ApiError(422, "VALIDATION_ERROR")
        return await service.record(token, body)

    chatbot_errors = {code: {"model": ErrorResponse} for code in (401, 403, 404, 422, 503)}

    @application.post(
        "/chatbot/messages",
        response_model=ChatMessageResponse,
        responses={code: {"model": ErrorResponse} for code in (401, 403, 408, 413, 415, 422, 503)},
        summary="Kirim pesan melalui gateway chatbot",
    )
    async def send_chatbot_message(
        request: Request,
        body: ChatMessageInput,
        token: Annotated[str, Depends(access_token)],
        service: Annotated[ChatGateway, Depends(chat_gateway)],
    ) -> ChatMessageResponse:
        if request.query_params:
            raise ApiError(422, "VALIDATION_ERROR")
        return await service.send(token, body)

    @application.get(
        "/chatbot/conversations/latest",
        response_model=list[ChatHistoryMessageResponse],
        responses=chatbot_errors,
        summary="Riwayat percakapan terbaru melalui gateway chatbot",
    )
    async def latest_chatbot_conversation(
        request: Request,
        token: Annotated[str, Depends(access_token)],
        service: Annotated[ChatGateway, Depends(chat_gateway)],
    ) -> list[ChatHistoryMessageResponse]:
        if request.query_params:
            raise ApiError(422, "VALIDATION_ERROR")
        return await service.latest_conversation(token)

    @application.delete(
        "/chatbot/conversations/{conversation_id}",
        status_code=204,
        responses=chatbot_errors,
        summary="Hapus percakapan melalui gateway chatbot",
    )
    async def delete_chatbot_conversation(
        request: Request,
        conversation_id: str,
        token: Annotated[str, Depends(access_token)],
        service: Annotated[ChatGateway, Depends(chat_gateway)],
    ) -> None:
        if request.query_params:
            raise ApiError(422, "VALIDATION_ERROR")
        await service.delete_conversation(token, conversation_id)

    @application.post(
        "/chatbot/conversations/{conversation_id}/summary-draft",
        response_model=SummaryDraftResponse,
        responses=chatbot_errors,
        summary="Buat draf ringkasan untuk psikolog melalui gateway chatbot",
    )
    async def chatbot_summary_draft(
        request: Request,
        conversation_id: str,
        token: Annotated[str, Depends(access_token)],
        service: Annotated[ChatGateway, Depends(chat_gateway)],
    ) -> SummaryDraftResponse:
        if request.query_params:
            raise ApiError(422, "VALIDATION_ERROR")
        return await service.summary_draft(token, conversation_id)

    @application.get(
        "/chatbot/memory",
        response_model=list[MemoryItemResponse],
        responses=chatbot_errors,
        summary="Daftar memori Asisten AI melalui gateway chatbot",
    )
    async def list_chatbot_memory(
        request: Request,
        token: Annotated[str, Depends(access_token)],
        service: Annotated[ChatGateway, Depends(chat_gateway)],
    ) -> list[MemoryItemResponse]:
        if request.query_params:
            raise ApiError(422, "VALIDATION_ERROR")
        return await service.list_memory(token)

    @application.delete(
        "/chatbot/memory/{memory_id}",
        status_code=204,
        responses=chatbot_errors,
        summary="Hapus satu item memori Asisten AI melalui gateway chatbot",
    )
    async def delete_chatbot_memory(
        request: Request,
        memory_id: str,
        token: Annotated[str, Depends(access_token)],
        service: Annotated[ChatGateway, Depends(chat_gateway)],
    ) -> None:
        if request.query_params:
            raise ApiError(422, "VALIDATION_ERROR")
        await service.delete_memory(token, memory_id)

    @application.delete(
        "/chatbot/memory",
        status_code=204,
        responses=chatbot_errors,
        summary="Hapus semua memori Asisten AI melalui gateway chatbot",
    )
    async def clear_chatbot_memory(
        request: Request,
        token: Annotated[str, Depends(access_token)],
        service: Annotated[ChatGateway, Depends(chat_gateway)],
    ) -> None:
        if request.query_params:
            raise ApiError(422, "VALIDATION_ERROR")
        await service.clear_memory(token)

    return application


app = create_app()
