"""Native sign-in is independent of Next.js cookies and server actions."""

import hmac
import os
import time
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from redis.asyncio import Redis

from app.core.redis import get_redis_client
from app.desktop_auth import desktop_signing_key, issue_desktop_token

router = APIRouter(prefix="/desktop", tags=["desktop"])


class DesktopSignInRequest(BaseModel):
    """Keep credential input bounded before performing secret comparisons."""

    passphrase: str = Field(min_length=1, max_length=1024)


@router.post("/auth")
async def sign_in(
    request: DesktopSignInRequest,
    redis: Annotated[Redis, Depends(get_redis_client)],
) -> dict[str, str | int]:
    """Exchange the installation passphrase under a shared brute-force budget."""
    if desktop_signing_key() is None:
        raise HTTPException(503, "Desktop access is not configured on this backend.")
    key = f"desktop_login:{int(time.time()) // 60}"
    count = await redis.incr(key)
    if count == 1:
        await redis.expire(key, 61)
    if count > 10:
        raise HTTPException(
            429,
            "Too many sign-in attempts. Try again in a minute.",
            headers={"Retry-After": "60"},
        )
    expected = os.environ["DESKTOP_ACCESS_PASSPHRASE"]
    if not hmac.compare_digest(request.passphrase.encode(), expected.encode()):
        raise HTTPException(401, "Incorrect desktop passphrase.")
    token, expires_at = issue_desktop_token()
    return {"access_token": token, "expires_at": expires_at, "token_type": "bearer"}
