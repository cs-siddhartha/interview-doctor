"""Exercise desktop boundaries without providers, model downloads, or live Redis."""

import os
import unittest
from unittest.mock import patch

from fastapi import Depends, FastAPI
from fastapi.testclient import TestClient

from app.core.redis import get_redis_client
from app.desktop_auth import issue_desktop_token, validate_desktop_token
from app.routers.desktop import router
from app.security import require_backend_token


class FakeRedis:
    """Provide the login counter used by this isolated HTTP contract test."""

    def __init__(self):
        self.count = 0

    async def incr(self, key):
        self.count += 1
        return self.count

    async def expire(self, key, lifetime):
        return True


class DesktopAuthTests(unittest.TestCase):
    """Web access and desktop access must coexist without sharing credentials."""

    def setUp(self):
        self.environment = patch.dict(
            os.environ,
            {
                "BACKEND_API_TOKEN": "server-only-secret",
                "DESKTOP_ACCESS_PASSPHRASE": "desktop-private-passphrase",
            },
        )
        self.environment.start()
        self.addCleanup(self.environment.stop)
        self.redis = FakeRedis()
        app = FastAPI()
        app.include_router(router, prefix="/api/v1")
        app.dependency_overrides[get_redis_client] = lambda: self.redis

        @app.get("/protected", dependencies=[Depends(require_backend_token)])
        def protected():
            return {"ok": True}

        self.client = TestClient(app)
        self.addCleanup(self.client.close)

    def test_sign_in_and_use_bearer(self):
        response = self.client.post(
            "/api/v1/desktop/auth", json={"passphrase": "desktop-private-passphrase"}
        )
        self.assertEqual(response.status_code, 200)
        token = response.json()["access_token"]
        self.assertNotIn("server-only-secret", token)
        self.assertEqual(
            self.client.get(
                "/protected", headers={"Authorization": f"Bearer {token}"}
            ).status_code,
            200,
        )

    def test_wrong_passphrase(self):
        response = self.client.post(
            "/api/v1/desktop/auth", json={"passphrase": "wrong"}
        )
        self.assertEqual(response.status_code, 401)

    def test_desktop_disabled_by_default(self):
        os.environ.pop("DESKTOP_ACCESS_PASSPHRASE")
        self.assertEqual(
            self.client.post(
                "/api/v1/desktop/auth", json={"passphrase": "any"}
            ).status_code,
            503,
        )

    def test_web_key_still_works_without_desktop_configuration(self):
        os.environ.pop("DESKTOP_ACCESS_PASSPHRASE")
        self.assertEqual(
            self.client.get(
                "/protected", headers={"X-Interview-Doctor-Key": "server-only-secret"}
            ).status_code,
            200,
        )

    def test_server_key_is_not_a_desktop_bearer(self):
        self.assertEqual(
            self.client.get(
                "/protected", headers={"Authorization": "Bearer server-only-secret"}
            ).status_code,
            401,
        )

    def test_invalid_tokens_cannot_reach_protected_routes(self):
        token, _ = issue_desktop_token()
        for value in [
            "garbage",
            token + "a",
            token.replace("desktop.", "websocket."),
            "desktop.1.nonce.é",
        ]:
            self.assertFalse(validate_desktop_token(value))
        self.assertEqual(self.client.get("/protected").status_code, 401)

    def test_expired_and_future_tokens_are_rejected(self):
        with patch("app.desktop_auth.time.time", return_value=1000):
            token, _ = issue_desktop_token()
        with patch("app.desktop_auth.time.time", return_value=1000 + 8 * 3600):
            self.assertFalse(validate_desktop_token(token))
        with patch("app.desktop_auth.time.time", return_value=999):
            self.assertFalse(validate_desktop_token(token))

    def test_rotating_either_secret_revokes_tokens(self):
        token, _ = issue_desktop_token()
        with patch.dict(os.environ, {"DESKTOP_ACCESS_PASSPHRASE": "rotated"}):
            self.assertFalse(validate_desktop_token(token))
        with patch.dict(os.environ, {"BACKEND_API_TOKEN": "rotated"}):
            self.assertFalse(validate_desktop_token(token))

    def test_tokens_are_unique(self):
        self.assertNotEqual(issue_desktop_token()[0], issue_desktop_token()[0])

    def test_sign_in_is_rate_limited(self):
        for _ in range(10):
            self.client.post("/api/v1/desktop/auth", json={"passphrase": "wrong"})
        response = self.client.post(
            "/api/v1/desktop/auth", json={"passphrase": "desktop-private-passphrase"}
        )
        self.assertEqual(response.status_code, 429)
        self.assertEqual(response.headers["Retry-After"], "60")


if __name__ == "__main__":
    unittest.main()
