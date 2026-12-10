"""Tests for GET/PUT /consents, crisisContacts config, and full chatbot gateway routes."""

import json
from contextlib import contextmanager

import httpx
import pytest
from pydantic import ValidationError

from app.main import create_app
from tests.helpers import KEY, TOKEN_A, TOKEN_B, USER_A, USER_B, local_client, settings
from tests.test_me import auth_user, profile

CHAT_ORIGIN = "http://127.0.0.1:8000"
SERVICE_KEY = "synthetic-interservice-key"


def test_config_returns_validated_crisis_contacts():
    contacts_json = json.dumps([
        {
            "label": "Konseling Telkom University",
            "phone": "022-7564108",
            "description": "Senin-Jumat, 08.00-16.00",
        }
    ])
    app = create_app(settings(crisis_contacts_json=contacts_json))
    with local_client(app) as client:
        res = client.get("/config")
        assert res.status_code == 200
        assert res.json()["crisisContacts"] == [
            {
                "label": "Konseling Telkom University",
                "phone": "022-7564108",
                "description": "Senin-Jumat, 08.00-16.00",
            }
        ]


@pytest.mark.parametrize(
    "bad_json",
    [
        "not-json",
        "{}",
        json.dumps([{"label": "", "phone": "119"}]),
        json.dumps([{"label": "Bad Phone", "phone": "abc"}]),
        json.dumps([{"label": "Ctrl\nChar", "phone": "119"}]),
        json.dumps([{"label": f"C{i}", "phone": "119"} for i in range(11)]),
    ],
)
def test_invalid_crisis_contacts_json_rejected(bad_json):
    with pytest.raises(ValidationError):
        settings(crisis_contacts_json=bad_json)


@contextmanager
def consents_client(*, role="PARTICIPANT", active=True, stored_rows=None):
    rows = list(stored_rows or [])
    writes = []

    def handler(request: httpx.Request) -> httpx.Response:
        assert request.headers["apikey"] == KEY
        identity = {f"Bearer {TOKEN_A}": USER_A, f"Bearer {TOKEN_B}": USER_B}.get(
            request.headers.get("authorization")
        )
        if request.url.path == "/auth/v1/user":
            if identity is None:
                return httpx.Response(401, json={"error_code": "bad_jwt"})
            return httpx.Response(200, json=auth_user(identity))
        if request.url.path == "/rest/v1/users":
            return httpx.Response(200, json=[profile(identity, role=role, is_active=active)])
        if request.url.path == "/rest/v1/consents":
            assert request.headers["accept-profile"] == "chatbot"
            if request.method == "GET":
                return httpx.Response(200, json=rows)
            if request.method == "POST":
                assert request.headers["content-profile"] == "chatbot"
                payload = json.loads(request.content.decode("utf-8"))
                writes.append(payload)
                rows.append(payload)
                return httpx.Response(201, json=[payload])
        raise AssertionError(f"Unexpected upstream request: {request.method} {request.url}")

    app = create_app(settings(), transport=httpx.MockTransport(handler))
    with local_client(app) as client:
        yield client, writes


def test_put_and_get_consents_roundtrip():
    with consents_client() as (client, writes):
        headers = {"Authorization": f"Bearer {TOKEN_A}"}
        body = {
            "version": 1,
            "grantedScopes": ["personalizeWithReport", "processData"],
            "grantedAt": "2026-12-10T08:00:00Z",
        }
        put_res = client.put("/consents", json=body, headers=headers)
        assert put_res.status_code == 200
        assert put_res.json()["version"] == 1
        # Canonical order: processData first.
        assert put_res.json()["grantedScopes"] == ["processData", "personalizeWithReport"]
        assert writes[0]["user_id"] == USER_A

        get_res = client.get("/consents", headers=headers)
        assert get_res.status_code == 200
        assert len(get_res.json()) == 1
        assert get_res.json()[0]["grantedScopes"] == ["processData", "personalizeWithReport"]


def test_put_consent_validation_and_role_guards():
    with consents_client() as (client, writes):
        headers = {"Authorization": f"Bearer {TOKEN_A}"}
        # Missing mandatory processData scope
        res = client.put(
            "/consents",
            json={
                "version": 1,
                "grantedScopes": ["personalizeWithReport"],
                "grantedAt": "2026-12-10T08:00:00Z",
            },
            headers=headers,
        )
        assert res.status_code == 422
        assert not writes
        # Unauthenticated
        assert client.get("/consents").status_code == 401

    with consents_client(role="PSYCHOLOGIST") as (client, writes):
        headers = {"Authorization": f"Bearer {TOKEN_A}"}
        assert client.get("/consents", headers=headers).status_code == 403
        assert not writes


def test_full_chatbot_gateway_proxy_endpoints():
    forwarded = []

    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.host == "project.example.invalid":
            if request.url.path == "/auth/v1/user":
                return httpx.Response(200, json=auth_user(USER_A))
            return httpx.Response(200, json=[profile(USER_A, role="PARTICIPANT", is_active=True)])

        forwarded.append((request.method, request.url.path, dict(request.headers)))
        assert request.headers["x-user-id"] == USER_A
        assert request.headers["x-service-key"] == SERVICE_KEY
        assert "authorization" not in request.headers

        if request.method == "GET" and request.url.path == "/chatbot/conversations/latest":
            return httpx.Response(
                200,
                json=[
                    {
                        "id": "m1",
                        "role": "user",
                        "type": "normal",
                        "text": "Halo",
                        "createdAt": "2026-12-10T08:00:00Z",
                        "conversationId": "conv_1",
                    },
                    {
                        "id": "m2",
                        "role": "assistant",
                        "type": "normal",
                        "text": "Halo juga!",
                        "createdAt": "2026-12-10T08:00:02Z",
                        "conversationId": "conv_1",
                    },
                ],
            )
        if request.method == "POST" and request.url.path == "/chatbot/conversations/conv_1/summary-draft":
            return httpx.Response(
                200,
                json={
                    "conversationId": "conv_1",
                    "status": "draft",
                    "summary": "Ringkasan",
                    "topics": ["stres"],
                    "tried": ["napas"],
                    "hopes": "Lebih tenang",
                    "note": "Draf",
                },
            )
        if request.method == "DELETE" and request.url.path == "/chatbot/conversations/conv_1":
            return httpx.Response(204)
        if request.method == "DELETE" and request.url.path == "/chatbot/conversations/missing":
            return httpx.Response(404, json={"detail": "not found"})
        if request.method == "GET" and request.url.path == "/chatbot/memory":
            return httpx.Response(
                200,
                json=[
                    {
                        "id": "mem_1",
                        "category": "yang_membantu",
                        "content": "Jalan sore",
                        "updatedAt": "2026-12-10T08:00:00Z",
                    }
                ],
            )
        if request.method == "DELETE" and request.url.path == "/chatbot/memory/mem_1":
            return httpx.Response(204)
        if request.method == "DELETE" and request.url.path == "/chatbot/memory":
            return httpx.Response(204)
        raise AssertionError(f"Unexpected: {request.method} {request.url}")

    app = create_app(
        settings(chatbot_base_url=CHAT_ORIGIN, chatbot_service_key=SERVICE_KEY),
        transport=httpx.MockTransport(handler),
    )
    headers = {"Authorization": f"Bearer {TOKEN_A}"}
    with local_client(app) as client:
        hist = client.get("/chatbot/conversations/latest", headers=headers)
        assert hist.status_code == 200
        assert [m["role"] for m in hist.json()] == ["user", "assistant"]

        draft = client.post("/chatbot/conversations/conv_1/summary-draft", headers=headers)
        assert draft.status_code == 200
        assert draft.json()["summary"] == "Ringkasan"

        assert client.delete("/chatbot/conversations/conv_1", headers=headers).status_code == 204
        assert client.delete("/chatbot/conversations/missing", headers=headers).status_code == 404
        # Invalid resource id with illegal chars rejected before reaching upstream
        assert client.delete("/chatbot/conversations/bad.id!", headers=headers).status_code == 422

        mem = client.get("/chatbot/memory", headers=headers)
        assert mem.status_code == 200 and len(mem.json()) == 1
        assert client.delete("/chatbot/memory/mem_1", headers=headers).status_code == 204
        assert client.delete("/chatbot/memory", headers=headers).status_code == 204
