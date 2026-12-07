import uuid

from fastapi.testclient import TestClient

import client_reports as cr
import main

client = TestClient(main.app)
ADMIN = {"X-Admin-Key": main.ADMIN_API_KEY}


def test_redact_masks_identifiers_but_keeps_rule_signals():
    t = ("Dear 9876543210, pay to ravi@okhdfc or mail ravi.k@gmail.com. "
         "Click https://bit.ly/x1?token=SECRET now. Your OTP is 123456. A/c 123456789012")
    out = cr.redact(t)
    assert "9876543210" not in out and "123456789012" not in out
    assert "ravi@okhdfc" not in out and "gmail.com" not in out
    assert "token=SECRET" not in out and "https://bit.ly/x1" in out
    assert "OTP is 123456" in out  # short numbers are kept: rules need them


def test_redact_masks_api_keys():
    assert "gsk_" not in cr.redact("key gsk_" + "a" * 30)


def test_error_fingerprint_ignores_addresses():
    a = cr.error_fingerprint("StateError", "#0 foo (a.dart:12)\n0x7f001234 bar")
    b = cr.error_fingerprint("StateError", "#0 foo (a.dart:12)\n0x7f009999 bar")
    c = cr.error_fingerprint("StateError", "#0 other (b.dart:3)")
    assert a == b != c


def test_wrong_answer_is_stored_masked_and_deduplicated():
    body = {"text": "Call 9876543210 to unblock your account now xq" + "z" * 5,
            "shown": "safe", "risk_score": 3, "expected": "scam", "source": "text"}
    assert client.post("/feedback/wrong-answer", json=body).status_code == 200
    assert client.post("/feedback/wrong-answer", json=body).status_code == 200
    rows = client.get("/api/wrong-answers", headers=ADMIN).json()
    mine = [r for r in rows if "unblock your account now xq" in r["text"]]
    assert len(mine) == 1 and "9876543210" not in mine[0]["text"]
    assert mine[0]["expected"] == "scam"


def test_wrong_answer_rejects_bad_input():
    base = {"shown": "safe", "risk_score": 3, "expected": "scam"}
    assert client.post("/feedback/wrong-answer", json={**base, "text": "x"}).status_code == 422
    assert client.post("/feedback/wrong-answer", json={**base, "text": "hello there", "expected": "bogus"}).status_code == 422


def test_admin_lists_need_the_key():
    assert client.get("/api/wrong-answers").status_code == 401
    assert client.get("/api/client-errors").status_code == 401


def test_client_error_groups_repeats(monkeypatch):
    sent = []

    async def fake(summary):
        sent.append(summary)

    monkeypatch.setattr(main, "_send_error_alert", fake)
    tag = uuid.uuid4().hex  # the test database persists between runs
    body = {"error_type": "RangeError", "message": "index 5 for user a@b.com",
            "stack": f"#0 testcrash_{tag} (x.dart:1)", "app_version": "1.0.0", "platform": "android"}
    r1 = client.post("/client-errors", json=body).json()
    r2 = client.post("/client-errors", json=body).json()
    assert r1["new"] is True and r2["new"] is False
    assert len(sent) == 1, "only the first sighting raises an alert"
    rows = client.get("/api/client-errors", headers=ADMIN).json()
    row = next(r for r in rows if tag in r["stack"])
    assert row["occurrences"] == 2 and "a@b.com" not in row["message"]
