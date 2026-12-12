"""Optional outside check for a phone number (IPQualityScore phone validation).

Off unless IPQUALITYSCORE_API_KEY is set. Only the digits being checked are
sent, never anything about the person asking. Results are kept for a day so a
repeat check does not use up the free quota. If the service is down, slow or
has no answer, the caller gets None and the app falls back to its own checks.
"""
import os
import time
from typing import Optional

import httpx

IPQS_KEY = os.getenv("IPQUALITYSCORE_API_KEY", "")
FLAG_SCORE = 85
_TTL = 24 * 3600
_cache: dict = {}


def enabled() -> bool:
    return bool(os.getenv("IPQUALITYSCORE_API_KEY", IPQS_KEY))


def interpret(data: dict) -> Optional[dict]:
    """Turn the provider's reply into what the app needs. None if unusable."""
    if not isinstance(data, dict) or not data.get("success"):
        return None
    score = data.get("fraud_score")
    score = int(score) if isinstance(score, (int, float)) else 0
    flags = []
    if data.get("recent_abuse"):
        flags.append("recent_abuse")
    if data.get("risky"):
        flags.append("risky")
    if data.get("VOIP"):
        flags.append("voip")
    if data.get("valid") is False:
        flags.append("invalid")
    flagged = score >= FLAG_SCORE or "recent_abuse" in flags
    return {"provider": "IPQualityScore", "score": score, "flags": flags, "flagged": flagged}


async def lookup(national_number: str) -> Optional[dict]:
    key = os.getenv("IPQUALITYSCORE_API_KEY", IPQS_KEY)
    if not key or not national_number.isdigit():
        return None
    hit = _cache.get(national_number)
    if hit and time.time() - hit[0] < _TTL:
        return hit[1]
    try:
        async with httpx.AsyncClient(timeout=4.0) as c:
            # The key is part of the path in this provider's API; httpx logging is
            # held at WARNING in main.py so it does not reach the host's logs.
            r = await c.get(
                f"https://ipqualityscore.com/api/json/phone/{key}/{national_number}",
                params={"country[]": "IN"},
            )
        if r.status_code != 200:
            return None
        result = interpret(r.json())
    except Exception:
        return None
    if len(_cache) > 5000:
        _cache.clear()
    _cache[national_number] = (time.time(), result)
    return result
