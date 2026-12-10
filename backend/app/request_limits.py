"""Bound JSON bodies before FastAPI parses them, without logging request data."""

import asyncio
import json

from starlette.responses import JSONResponse

from .auth import MESSAGES

POST_BODY_LIMITS = {"/checkins": 4096, "/chatbot/messages": 64 * 1024}
PUT_BODY_LIMITS = {"/consents": 4096}
METHOD_BODY_LIMITS = {"POST": POST_BODY_LIMITS, "PUT": PUT_BODY_LIMITS}


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError("Duplicate JSON key")
        result[key] = value
    return result


class JsonBodyLimit:
    def __init__(self, app):
        self.app = app

    async def __call__(self, scope, receive, send):
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return
        route_limits = METHOD_BODY_LIMITS.get(scope["method"])
        max_bytes = route_limits.get(scope["path"].rstrip("/")) if route_limits else None
        if max_bytes is None:
            await self.app(scope, receive, send)
            return

        async def reject(status, code):
            response = JSONResponse(
                status_code=status,
                content={"error": code, "message": MESSAGES[code]},
                headers={"Cache-Control": "private, no-store, max-age=0", "Pragma": "no-cache"},
            )
            await response(scope, receive, send)

        types = [v for k, v in scope["headers"] if k.lower() == b"content-type"]
        if len(types) != 1 or types[0].split(b";", 1)[0].strip().lower() != b"application/json":
            await reject(415, "UNSUPPORTED_MEDIA_TYPE")
            return
        chunks, size = [], 0
        try:
            async with asyncio.timeout(10):
                while True:
                    message = await receive()
                    if message["type"] == "http.disconnect":
                        return
                    chunk = message.get("body", b"")
                    size += len(chunk)
                    if size > max_bytes:
                        await reject(413, "PAYLOAD_TOO_LARGE")
                        return
                    chunks.append(chunk)
                    if not message.get("more_body", False):
                        break
        except TimeoutError:
            await reject(408, "REQUEST_TIMEOUT")
            return

        body = b"".join(chunks)
        try:
            json.loads(body, object_pairs_hook=unique_object)
        except (ValueError, UnicodeError, RecursionError):
            await reject(422, "VALIDATION_ERROR")
            return

        delivered = False

        async def replay():
            nonlocal delivered
            if not delivered:
                delivered = True
                return {"type": "http.request", "body": body, "more_body": False}
            return await receive()

        await self.app(scope, replay, send)
