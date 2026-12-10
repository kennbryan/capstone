"""Authenticate and forward mobile chatbot requests to the internal service."""

import asyncio
import json
import re
from contextlib import aclosing
from typing import Literal

import httpx
from pydantic import (
    AwareDatetime, BaseModel, ConfigDict, Field, JsonValue, StrictBool,
    StrictStr, TypeAdapter, ValidationError, field_validator,
)

from .auth import ApiError, ProfileService
from .config import Settings

CHAT_TIMEOUT_SECONDS = 30.0
MAX_REPLY_BYTES = 256 * 1024
MAX_HISTORY_BYTES = 512 * 1024
SAFE_RESOURCE_ID = re.compile(r"^[A-Za-z0-9_-]{1,64}$")


class ChatMessageInput(BaseModel):
    model_config = ConfigDict(extra="forbid")

    text: StrictStr = Field(min_length=1, max_length=4000)
    conversationId: StrictStr | None = Field(None, min_length=1, max_length=64)
    displayName: StrictStr | None = Field(None, max_length=60)
    allowReportContext: StrictBool | None = None

    @field_validator("text", "conversationId", "displayName", mode="before")
    @classmethod
    def validate_text(cls, value):
        if isinstance(value, str):
            if "\x00" in value:
                raise ValueError("Invalid text")
            try:
                value.encode("utf-8")
            except UnicodeError:
                raise ValueError("Invalid text") from None
        return value

    @field_validator("text", "conversationId")
    @classmethod
    def reject_blank(cls, value: str | None) -> str | None:
        if value is not None and not value.strip():
            raise ValueError("Must not be blank")
        return value


class ChatSource(BaseModel):
    articleId: str
    title: str
    sourceName: str | None = None
    url: str | None = None


class ChatSuggestion(BaseModel):
    kind: str
    title: str
    id: str | None = None


class ChatAction(BaseModel):
    type: str
    label: str
    payload: dict[str, JsonValue] = Field(default_factory=dict)

    @field_validator("payload")
    @classmethod
    def validate_payload(cls, value: dict[str, JsonValue]) -> dict[str, JsonValue]:
        # Validate nested numbers before sending JSON to Flutter.
        json.dumps(value, allow_nan=False)
        return value


class ChatMessageResponse(BaseModel):
    id: str
    role: Literal["assistant"]
    type: Literal["normal", "crisis"]
    text: str
    createdAt: AwareDatetime
    conversationId: str
    sources: list[ChatSource] = Field(default_factory=list)
    suggestions: list[ChatSuggestion] = Field(default_factory=list)
    actions: list[ChatAction] = Field(default_factory=list)


class ChatHistoryMessageResponse(BaseModel):
    id: str
    role: Literal["user", "assistant"]
    type: Literal["normal", "crisis"]
    text: str
    createdAt: AwareDatetime
    conversationId: str
    sources: list[ChatSource] = Field(default_factory=list)
    suggestions: list[ChatSuggestion] = Field(default_factory=list)
    actions: list[ChatAction] = Field(default_factory=list)


class SummaryDraftResponse(BaseModel):
    conversationId: str
    status: str = "draft"
    summary: str
    topics: list[str] = Field(default_factory=list)
    tried: list[str] = Field(default_factory=list)
    hopes: str = ""
    note: str = ""


class MemoryItemResponse(BaseModel):
    id: str
    category: str
    content: str
    updatedAt: AwareDatetime


_HISTORY_LIST_ADAPTER = TypeAdapter(list[ChatHistoryMessageResponse])
_MEMORY_LIST_ADAPTER = TypeAdapter(list[MemoryItemResponse])


def _validate_resource_id(value: str) -> str:
    if not SAFE_RESOURCE_ID.fullmatch(value):
        raise ApiError(422, "VALIDATION_ERROR")
    return value


class ChatGateway:
    def __init__(self, settings: Settings, client: httpx.AsyncClient, profiles: ProfileService):
        self._url = settings.chatbot_base_url
        self._key = settings.chatbot_service_key
        self._client = client
        self._profiles = profiles

    async def _require_participant_and_config(self, token: str) -> str:
        profile = await self._profiles.verified_profile(token)
        if profile.role != "PARTICIPANT":
            raise ApiError(403, "FORBIDDEN")
        if self._url is None or self._key is None:
            raise ApiError(503, "CHATBOT_UNAVAILABLE")
        return str(profile.id)

    def _service_headers(self, user_id: str) -> dict[str, str]:
        return {
            "X-User-Id": user_id,
            "X-Service-Key": self._key.get_secret_value(),
            "Accept": "application/json",
            "Accept-Encoding": "identity",
        }

    async def _read_json_bytes(
        self,
        request: httpx.Request,
        *,
        max_bytes: int = MAX_REPLY_BYTES,
        allow_404: bool = False,
    ) -> bytes:
        async with asyncio.timeout(CHAT_TIMEOUT_SECONDS):
            async with aclosing(await self._client.send(request, stream=True)) as response:
                if allow_404 and response.status_code == 404:
                    raise ApiError(404, "NOT_FOUND")
                content_type = response.headers.get("content-type", "").split(";", 1)[0].strip().lower()
                encoding = response.headers.get("content-encoding", "identity").strip().lower()
                if response.status_code != 200 or content_type != "application/json" or encoding != "identity":
                    raise ApiError(503, "CHATBOT_UNAVAILABLE")
                reply = bytearray()
                async for chunk in response.aiter_bytes():
                    if len(reply) + len(chunk) > max_bytes:
                        raise ApiError(503, "CHATBOT_UNAVAILABLE")
                    reply.extend(chunk)
                return bytes(reply)

    async def send(self, token: str, body: ChatMessageInput) -> ChatMessageResponse:
        user_id = await self._require_participant_and_config(token)
        # Construct a new request. The caller's token, headers, and query are
        # never forwarded. The dedicated client does not add stored cookies
        # to this explicit request. displayName is an optional presentation hint.
        try:
            request = httpx.Request(
                "POST",
                f"{self._url.get_secret_value()}/chatbot/messages",
                headers=self._service_headers(user_id),
                json=body.model_dump(exclude_none=True),
            )
            reply = await self._read_json_bytes(request)
            return ChatMessageResponse.model_validate_json(reply)
        except ApiError:
            raise
        except (httpx.HTTPError, httpx.InvalidURL, TimeoutError, ValidationError, ValueError, RecursionError):
            # A POST may already have been processed, so never retry here.
            raise ApiError(503, "CHATBOT_UNAVAILABLE") from None

    async def latest_conversation(self, token: str) -> list[ChatHistoryMessageResponse]:
        user_id = await self._require_participant_and_config(token)
        try:
            request = httpx.Request(
                "GET",
                f"{self._url.get_secret_value()}/chatbot/conversations/latest",
                headers=self._service_headers(user_id),
            )
            reply = await self._read_json_bytes(request, max_bytes=MAX_HISTORY_BYTES)
            return _HISTORY_LIST_ADAPTER.validate_json(reply)
        except ApiError:
            raise
        except (httpx.HTTPError, httpx.InvalidURL, TimeoutError, ValidationError, ValueError, RecursionError):
            raise ApiError(503, "CHATBOT_UNAVAILABLE") from None

    async def delete_conversation(self, token: str, conversation_id: str) -> None:
        safe_id = _validate_resource_id(conversation_id)
        user_id = await self._require_participant_and_config(token)
        try:
            request = httpx.Request(
                "DELETE",
                f"{self._url.get_secret_value()}/chatbot/conversations/{safe_id}",
                headers=self._service_headers(user_id),
            )
            async with asyncio.timeout(CHAT_TIMEOUT_SECONDS):
                async with aclosing(await self._client.send(request, stream=True)) as response:
                    if response.status_code == 404:
                        raise ApiError(404, "NOT_FOUND")
                    if response.status_code not in (200, 204):
                        raise ApiError(503, "CHATBOT_UNAVAILABLE")
        except ApiError:
            raise
        except (httpx.HTTPError, httpx.InvalidURL, TimeoutError, ValueError):
            raise ApiError(503, "CHATBOT_UNAVAILABLE") from None

    async def summary_draft(self, token: str, conversation_id: str) -> SummaryDraftResponse:
        safe_id = _validate_resource_id(conversation_id)
        user_id = await self._require_participant_and_config(token)
        try:
            request = httpx.Request(
                "POST",
                f"{self._url.get_secret_value()}/chatbot/conversations/{safe_id}/summary-draft",
                headers=self._service_headers(user_id),
            )
            reply = await self._read_json_bytes(request, allow_404=True)
            return SummaryDraftResponse.model_validate_json(reply)
        except ApiError:
            raise
        except (httpx.HTTPError, httpx.InvalidURL, TimeoutError, ValidationError, ValueError, RecursionError):
            raise ApiError(503, "CHATBOT_UNAVAILABLE") from None

    async def list_memory(self, token: str) -> list[MemoryItemResponse]:
        user_id = await self._require_participant_and_config(token)
        try:
            request = httpx.Request(
                "GET",
                f"{self._url.get_secret_value()}/chatbot/memory",
                headers=self._service_headers(user_id),
            )
            reply = await self._read_json_bytes(request)
            return _MEMORY_LIST_ADAPTER.validate_json(reply)
        except ApiError:
            raise
        except (httpx.HTTPError, httpx.InvalidURL, TimeoutError, ValidationError, ValueError, RecursionError):
            raise ApiError(503, "CHATBOT_UNAVAILABLE") from None

    async def delete_memory(self, token: str, memory_id: str) -> None:
        safe_id = _validate_resource_id(memory_id)
        user_id = await self._require_participant_and_config(token)
        try:
            request = httpx.Request(
                "DELETE",
                f"{self._url.get_secret_value()}/chatbot/memory/{safe_id}",
                headers=self._service_headers(user_id),
            )
            async with asyncio.timeout(CHAT_TIMEOUT_SECONDS):
                async with aclosing(await self._client.send(request, stream=True)) as response:
                    if response.status_code == 404:
                        raise ApiError(404, "NOT_FOUND")
                    if response.status_code not in (200, 204):
                        raise ApiError(503, "CHATBOT_UNAVAILABLE")
        except ApiError:
            raise
        except (httpx.HTTPError, httpx.InvalidURL, TimeoutError, ValueError):
            raise ApiError(503, "CHATBOT_UNAVAILABLE") from None

    async def clear_memory(self, token: str) -> None:
        user_id = await self._require_participant_and_config(token)
        try:
            request = httpx.Request(
                "DELETE",
                f"{self._url.get_secret_value()}/chatbot/memory",
                headers=self._service_headers(user_id),
            )
            async with asyncio.timeout(CHAT_TIMEOUT_SECONDS):
                async with aclosing(await self._client.send(request, stream=True)) as response:
                    if response.status_code not in (200, 204):
                        raise ApiError(503, "CHATBOT_UNAVAILABLE")
        except ApiError:
            raise
        except (httpx.HTTPError, httpx.InvalidURL, TimeoutError, ValueError):
            raise ApiError(503, "CHATBOT_UNAVAILABLE") from None
