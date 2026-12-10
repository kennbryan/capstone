"""Append-only companion consent contracts and user-scoped PostgREST persistence."""

import asyncio
from datetime import datetime
from typing import Literal
from uuid import UUID

import httpx
from pydantic import AwareDatetime, BaseModel, ConfigDict, Field, StrictInt, ValidationError, field_validator

from .auth import ApiError, ProfileService, _error_code, unauthorized
from .config import Settings

ConsentScope = Literal["processData", "personalizeWithReport"]
SCOPE_ORDER = ("processData", "personalizeWithReport")
MAX_CONSENT_HISTORY = 200
SELECT_COLUMNS = "user_id,version,granted_scopes,granted_at"


class ConsentInput(BaseModel):
    model_config = ConfigDict(extra="forbid")

    version: StrictInt = Field(ge=1)
    grantedScopes: list[ConsentScope] = Field(min_length=1, max_length=2)
    grantedAt: AwareDatetime

    @field_validator("grantedScopes")
    @classmethod
    def require_process_data_and_canonicalize(cls, value: list[ConsentScope]) -> list[ConsentScope]:
        unique = set(value)
        if "processData" not in unique:
            raise ValueError("processData scope is required")
        return [scope for scope in SCOPE_ORDER if scope in unique]


class StoredConsent(BaseModel):
    user_id: UUID
    version: StrictInt = Field(ge=1)
    granted_scopes: list[ConsentScope] = Field(min_length=1, max_length=2)
    granted_at: AwareDatetime


class ConsentResponse(BaseModel):
    version: int
    grantedScopes: list[ConsentScope]
    grantedAt: datetime


def consents_unavailable() -> ApiError:
    return ApiError(503, "CONSENTS_UNAVAILABLE")


class ConsentService:
    def __init__(self, settings: Settings, client: httpx.AsyncClient, profiles: ProfileService):
        self._base_url = settings.supabase_url.get_secret_value()
        self._key = settings.supabase_publishable_key.get_secret_value()
        self._client = client
        self._profiles = profiles

    def _headers(self, token: str, *, write: bool = False) -> dict[str, str]:
        headers = {
            "apikey": self._key,
            "Authorization": f"Bearer {token}",
            "Accept-Profile": "chatbot",
        }
        if write:
            headers.update({
                "Content-Profile": "chatbot",
                "Prefer": "return=representation",
            })
        return headers

    async def _participant(self, token: str) -> UUID:
        profile = await self._profiles.verified_profile(token)
        if profile.role != "PARTICIPANT":
            raise ApiError(403, "FORBIDDEN")
        return profile.id

    @staticmethod
    def _rows(response: httpx.Response) -> list[StoredConsent]:
        if response.status_code == 401 and _error_code(response) in {"PGRST301", "PGRST302", "PGRST303"}:
            raise unauthorized()
        if response.status_code not in (200, 201):
            raise consents_unavailable()
        body = response.json()
        if not isinstance(body, list) or len(body) > MAX_CONSENT_HISTORY:
            raise consents_unavailable()
        return [StoredConsent.model_validate(item) for item in body]

    @staticmethod
    def _response(row: StoredConsent) -> ConsentResponse:
        return ConsentResponse(
            version=row.version,
            grantedScopes=row.granted_scopes,
            grantedAt=row.granted_at,
        )

    async def list(self, token: str) -> list[ConsentResponse]:
        try:
            async with asyncio.timeout(15):
                user_id = await self._participant(token)
                response = await self._client.get(
                    f"{self._base_url}/rest/v1/consents",
                    headers=self._headers(token),
                    params=[
                        ("select", SELECT_COLUMNS),
                        ("user_id", f"eq.{user_id}"),
                        ("order", "granted_at.asc"),
                        ("limit", str(MAX_CONSENT_HISTORY)),
                    ],
                )
                rows = self._rows(response)
                for row in rows:
                    if row.user_id != user_id:
                        raise consents_unavailable()
                return [self._response(row) for row in rows]
        except (httpx.HTTPError, TimeoutError, ValidationError, ValueError):
            raise consents_unavailable() from None

    async def record(self, token: str, body: ConsentInput) -> ConsentResponse:
        try:
            async with asyncio.timeout(15):
                user_id = await self._participant(token)
                response = await self._client.post(
                    f"{self._base_url}/rest/v1/consents",
                    headers=self._headers(token, write=True),
                    params={"select": SELECT_COLUMNS},
                    json={
                        "user_id": str(user_id),
                        "version": body.version,
                        "granted_scopes": list(body.grantedScopes),
                        "granted_at": body.grantedAt.isoformat(),
                    },
                )
                rows = self._rows(response)
                if len(rows) != 1:
                    raise consents_unavailable()
                row = rows[0]
                if row.user_id != user_id or row.version != body.version:
                    raise consents_unavailable()
                return self._response(row)
        except (httpx.HTTPError, TimeoutError, ValidationError, ValueError):
            raise consents_unavailable() from None
