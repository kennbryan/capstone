"""Load configuration without exposing connection details in errors."""

import json
from pathlib import Path
import re
from urllib.parse import urlsplit

from pydantic import SecretStr, ValidationError, field_validator, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

from .schemas import CrisisContactResponse

BACKEND_DIR = Path(__file__).resolve().parent.parent
MAX_CRISIS_CONTACTS = 10


def _parse_crisis_contacts(raw: str) -> list[CrisisContactResponse]:
    trimmed = raw.strip()
    if not trimmed:
        return []
    try:
        parsed = json.loads(trimmed)
    except ValueError:
        raise ValueError("CRISIS_CONTACTS_JSON must be a valid JSON array") from None
    if not isinstance(parsed, list) or len(parsed) > MAX_CRISIS_CONTACTS:
        raise ValueError("CRISIS_CONTACTS_JSON must be an array of at most 10 contacts")
    contacts: list[CrisisContactResponse] = []
    for item in parsed:
        if not isinstance(item, dict):
            raise ValueError("Each crisis contact must be an object")
        label = item.get("label")
        phone = item.get("phone")
        description = item.get("description")
        if not isinstance(label, str) or not 1 <= len(label.strip()) <= 100:
            raise ValueError("Crisis contact label must be 1-100 characters")
        if not isinstance(phone, str) or not re.fullmatch(r"[0-9+\-\s]{3,24}", phone.strip()):
            raise ValueError("Crisis contact phone must contain 3-24 valid dial characters")
        if description is not None:
            if not isinstance(description, str) or len(description.strip()) > 200:
                raise ValueError("Crisis contact description must be at most 200 characters")
            description = description.strip() or None
        for text in (label, phone, description or ""):
            if any(ord(c) < 32 for c in text):
                raise ValueError("Control characters are not allowed in crisis contacts")
        contacts.append(
            CrisisContactResponse(
                label=label.strip(),
                phone=phone.strip(),
                description=description,
            )
        )
    return contacts


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=BACKEND_DIR / ".env",
        env_file_encoding="utf-8",
        extra="ignore",
        hide_input_in_errors=True,
    )

    supabase_url: SecretStr
    supabase_publishable_key: SecretStr
    chatbot_base_url: SecretStr | None = None
    chatbot_service_key: SecretStr | None = None
    assessment_website_url: str = ""
    psychologist_whatsapp_number: str | None = None
    crisis_contacts_json: str = ""
    consent_version: int = 1
    local_web_cors: bool = False

    @field_validator("crisis_contacts_json")
    @classmethod
    def validate_crisis_contacts_json(cls, value: str) -> str:
        _parse_crisis_contacts(value)
        return value.strip()

    @property
    def parsed_crisis_contacts(self) -> list[CrisisContactResponse]:
        return _parse_crisis_contacts(self.crisis_contacts_json)

    @field_validator("chatbot_base_url")
    @classmethod
    def validate_chatbot_url(cls, value: SecretStr | None) -> SecretStr | None:
        if value is None:
            return None
        raw = value.get_secret_value().strip()
        try:
            url = urlsplit(raw)
            port = url.port
            valid = (
                (url.scheme == "https" or (
                    url.scheme == "http" and url.hostname in {"localhost", "127.0.0.1", "::1"}
                ))
                and bool(url.hostname)
                and url.username is None
                and url.password is None
                and url.path in ("", "/")
                and not url.query
                and not url.fragment
                and not any(char.isspace() or ord(char) < 32 for char in raw)
                and (port is None or port > 0)
            )
        except ValueError:
            valid = False
        if not valid:
            raise ValueError("CHATBOT_BASE_URL must be an HTTPS origin or local HTTP origin")
        return SecretStr(raw.rstrip("/"))

    @field_validator("chatbot_service_key")
    @classmethod
    def validate_chatbot_key(cls, value: SecretStr | None) -> SecretStr | None:
        if value is not None:
            key = value.get_secret_value()
            if not 1 <= len(key) <= 256 or any(not 33 <= ord(char) <= 126 for char in key):
                raise ValueError("CHATBOT_SERVICE_KEY must be a nonempty ASCII header value")
        return value

    @model_validator(mode="after")
    def validate_chatbot_pair(self) -> "Settings":
        if (self.chatbot_base_url is None) != (self.chatbot_service_key is None):
            raise ValueError("CHATBOT_BASE_URL and CHATBOT_SERVICE_KEY must be configured together")
        return self

    @field_validator("assessment_website_url")
    @classmethod
    def validate_website_url(cls, value: str) -> str:
        raw = value.strip()
        if not raw:
            return ""
        try:
            url = urlsplit(raw)
            valid = (
                url.scheme == "https"
                and bool(url.hostname)
                and url.username is None
                and url.password is None
                and not url.fragment
                and not any(char.isspace() or ord(char) < 32 for char in raw)
            )
            _ = url.port
        except ValueError:
            valid = False
        if not valid:
            raise ValueError("ASSESSMENT_WEBSITE_URL must be an HTTPS URL")
        return raw.rstrip("/") if url.path in ("", "/") and not url.query else raw

    @field_validator("psychologist_whatsapp_number")
    @classmethod
    def validate_whatsapp_number(cls, value: str | None) -> str | None:
        if value is None:
            return None
        raw = value.strip()
        if not raw:
            return None
        if not re.fullmatch(r"[1-9][0-9]{7,15}", raw):
            raise ValueError("PSYCHOLOGIST_WHATSAPP_NUMBER must contain 8-16 digits without '+'")
        return raw

    @field_validator("consent_version")
    @classmethod
    def validate_consent_version(cls, value: int) -> int:
        if type(value) is not int or value < 1:
            raise ValueError("CONSENT_VERSION must be a positive integer")
        return value

    @field_validator("supabase_url")
    @classmethod
    def validate_url(cls, value: SecretStr) -> SecretStr:
        raw = value.get_secret_value().strip()
        try:
            url = urlsplit(raw)
            valid = (
                url.scheme == "https"
                and bool(url.hostname)
                and url.username is None
                and url.password is None
                and url.path in ("", "/")
                and not url.query
                and not url.fragment
                and not any(char.isspace() for char in raw)
            )
            _ = url.port
        except ValueError:
            valid = False
        if not valid:
            raise ValueError("SUPABASE_URL must be an HTTPS project base URL")
        return SecretStr(raw.rstrip("/"))

    @field_validator("supabase_publishable_key")
    @classmethod
    def validate_key(cls, value: SecretStr) -> SecretStr:
        raw = value.get_secret_value().strip()
        if (
            not raw.startswith("sb_publishable_")
            or len(raw) <= len("sb_publishable_")
            or any(char.isspace() for char in raw)
        ):
            raise ValueError("A Supabase publishable key is required")
        return SecretStr(raw)


def load_settings() -> Settings:
    try:
        return Settings()
    except (ValidationError, OSError, ValueError):
        # Do not chain errors: they can contain environment values.
        raise RuntimeError(
            "Invalid backend configuration. Check SUPABASE_URL and "
            "SUPABASE_PUBLISHABLE_KEY and any CHATBOT_* settings in backend/.env."
        ) from None
