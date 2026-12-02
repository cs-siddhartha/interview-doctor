"""Short-lived access for the native client without exposing the server key."""

import hashlib
import hmac
import os
import secrets
import time

DESKTOP_TOKEN_LIFETIME_SECONDS = 8 * 60 * 60


def desktop_signing_key() -> bytes | None:
    """Bind desktop tokens to both secrets so rotating either revokes access."""
    server_key = os.getenv("BACKEND_API_TOKEN")
    passphrase = os.getenv("DESKTOP_ACCESS_PASSPHRASE")
    if not server_key or not passphrase:
        return None
    return hmac.digest(server_key.encode(), passphrase.encode(), "sha256")


def issue_desktop_token() -> tuple[str, int]:
    """Issue a purpose-separated, unpredictable token for this private installation."""
    key = desktop_signing_key()
    if key is None:
        raise ValueError("Desktop access is not configured.")
    expires_at = int(time.time()) + DESKTOP_TOKEN_LIFETIME_SECONDS
    message = f"desktop.{expires_at}.{secrets.token_hex(16)}"
    signature = hmac.new(key, message.encode(), hashlib.sha256).hexdigest()
    return f"{message}.{signature}", expires_at


def validate_desktop_token(token: str) -> bool:
    """Reject expired, altered, cross-purpose, or disabled desktop credentials."""
    key = desktop_signing_key()
    if key is None or len(token) > 256:
        return False
    try:
        purpose, expiry, nonce, signature = token.split(".")
        expires_at = int(expiry)
    except (ValueError, TypeError):
        return False
    now = int(time.time())
    if (
        purpose != "desktop"
        or len(nonce) != 32
        or expires_at <= now
        or expires_at > now + DESKTOP_TOKEN_LIFETIME_SECONDS
    ):
        return False
    message = f"{purpose}.{expiry}.{nonce}"
    expected = hmac.new(key, message.encode(), hashlib.sha256).hexdigest()
    return hmac.compare_digest(signature.encode(), expected.encode())
