import asyncio

from fastapi.testclient import TestClient

import main
import phone_lookup

client = TestClient(main.app)


def test_interpret_flags_recent_abuse_even_with_low_score():
    r = phone_lookup.interpret({"success": True, "fraud_score": 20, "recent_abuse": True, "VOIP": True})
    assert r["flagged"] and "recent_abuse" in r["flags"] and "voip" in r["flags"]


def test_interpret_flags_high_score_and_ignores_clean():
    assert phone_lookup.interpret({"success": True, "fraud_score": 90})["flagged"]
    assert not phone_lookup.interpret({"success": True, "fraud_score": 10})["flagged"]


def test_interpret_unusable_reply_is_none():
    assert phone_lookup.interpret({"success": False}) is None
    assert phone_lookup.interpret("nope") is None


def test_lookup_off_without_key(monkeypatch):
    monkeypatch.delenv("IPQUALITYSCORE_API_KEY", raising=False)
    monkeypatch.setattr(phone_lookup, "IPQS_KEY", "")
    assert asyncio.run(phone_lookup.lookup("9876501234")) is None


def test_reputation_carries_outside_result(monkeypatch):
    async def fake(n):
        return {"provider": "IPQualityScore", "score": 95, "flags": ["recent_abuse"], "flagged": True}
    monkeypatch.setattr(phone_lookup, "lookup", fake)
    r = client.get("/reputation/phone/+91 90000 12345").json()
    assert r["external_flagged"] is True and r["external_score"] == 95
    assert r["reported"] is False


def test_reputation_without_key_has_no_outside_fields(monkeypatch):
    async def none(n):
        return None
    monkeypatch.setattr(phone_lookup, "lookup", none)
    r = client.get("/reputation/phone/9000012346").json()
    assert r["external_flagged"] is False and r["external_provider"] is None
