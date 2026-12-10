"""Contract tests for GET /config and allowReportContext forwarding."""

import json

import httpx
import pytest
from pydantic import ValidationError

from app.main import create_app
from tests.helpers import TOKEN_A, USER_A, local_client, settings


def test_health_endpoint_returns_ok_without_auth():
    with local_client(create_app(settings())) as client:
        res = client.get("/health")
        assert res.status_code == 200
        assert res.json() == {"status": "ok"}
        assert "private, no-store" in res.headers["cache-control"]
        assert client.get("/health?extra=1").status_code == 422


def test_public_config_endpoint_returns_flutter_shape_without_auth():
    app = create_app(
        settings(
            assessment_website_url="https://wellbeing.telkomuniversity.ac.id/",
            psychologist_whatsapp_number="6281234567890",
            consent_version=2,
        )
    )
    with local_client(app) as client:
        res = client.get("/config")
        assert res.status_code == 200
        assert res.json() == {
            "assessmentWebsiteUrl": "https://wellbeing.telkomuniversity.ac.id",
            "whatsappNumber": "6281234567890",
            "crisisContacts": [],
            "consentVersion": 2,
        }
        assert "private, no-store" in res.headers["cache-control"]


def test_public_config_defaults_and_rejects_query_params():
    with local_client(create_app(settings())) as client:
        res = client.get("/config")
        assert res.status_code == 200
        assert res.json() == {
            "assessmentWebsiteUrl": "",
            "whatsappNumber": None,
            "crisisContacts": [],
            "consentVersion": 1,
        }
        assert client.get("/config?extra=1").status_code == 422


@pytest.mark.parametrize(
    "bad_kwargs",
    [
        {"assessment_website_url": "http://insecure.example.invalid"},
        {"assessment_website_url": "https://user:pass@site.example.invalid"},
        {"assessment_website_url": "https://site.example.invalid/#frag"},
        {"psychologist_whatsapp_number": "+628123456789"},
        {"psychologist_whatsapp_number": "08123"},
        {"consent_version": 0},
    ],
)
def test_invalid_remote_config_settings_are_rejected(bad_kwargs):
    with pytest.raises(ValidationError):
        settings(**bad_kwargs)


def test_chat_gateway_forwards_allow_report_context_boolean():
    forwarded_bodies = []

    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.path == "/auth/v1/user":
            return httpx.Response(200, json={"id": USER_A, "email_confirmed_at": "2026-01-01T00:00:00Z"})
        if request.url.path == "/rest/v1/users":
            return httpx.Response(
                200,
                json=[
                    {
                        "id": USER_A,
                        "full_name": "Peserta",
                        "email": "peserta@example.invalid",
                        "role": "PARTICIPANT",
                        "is_active": True,
                    }
                ],
            )
        if request.url.path == "/chatbot/messages":
            forwarded_bodies.append(json.loads(request.content.decode("utf-8")))
            return httpx.Response(
                200,
                json={
                    "id": "msg_1",
                    "role": "assistant",
                    "type": "normal",
                    "text": "Halo!",
                    "createdAt": "2026-12-02T10:00:00Z",
                    "conversationId": "conv_1",
                },
            )
        raise AssertionError(request.url)

    app = create_app(
        settings(chatbot_base_url="http://127.0.0.1:8000", chatbot_service_key="svc-secret"),
        transport=httpx.MockTransport(handler),
    )
    with local_client(app) as client:
        res = client.post(
            "/chatbot/messages",
            headers={"Authorization": f"Bearer {TOKEN_A}"},
            json={"text": "Halo", "allowReportContext": False},
        )
        assert res.status_code == 200
        assert forwarded_bodies == [{"text": "Halo", "allowReportContext": False}]
