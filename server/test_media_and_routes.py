from __future__ import annotations
"""Regression tests for image/voice analysis, URL reputation lookups, breach
lookups and batch scanning.

Run:  cd server && python -m pytest test_media_and_routes.py -q

No API keys or network are needed: transcription and the breach upstream are
replaced with stubs, and the OCR test skips itself when the Tesseract binary is
not installed.
"""

import io
import shutil
import zipfile

import pytest
from fastapi.testclient import TestClient

import main
from main import app

main.limiter.enabled = False
client = TestClient(app)


def _png_with_text(text: str) -> bytes:
    from PIL import Image, ImageDraw, ImageFont

    img = Image.new("RGB", (900, 160), "white")
    draw = ImageDraw.Draw(img)
    try:
        font = ImageFont.load_default(size=40)
    except TypeError:
        font = ImageFont.load_default()
    draw.text((20, 50), text, fill="black", font=font)
    buf = io.BytesIO()
    img.save(buf, "PNG")
    return buf.getvalue()


# ── /analyze-image ───────────────────────────────────────────────────────────

def test_image_not_an_image_is_400_not_a_safe_verdict():
    r = client.post("/analyze-image", files={"file": ("s.png", b"garbage bytes")})
    assert r.status_code in (400, 503)  # 503 only when OCR libs are absent
    assert "classification" not in r.json()


def test_image_empty_is_400():
    r = client.post("/analyze-image", files={"file": ("s.png", b"")})
    assert r.status_code == 400


def test_image_too_large_is_413():
    big = b"\x00" * (main.MAX_IMAGE_SIZE + 10)
    r = client.post("/analyze-image", files={"file": ("s.png", big)})
    assert r.status_code == 413


def test_image_ocr_unavailable_is_503(monkeypatch):
    def boom(_):
        raise RuntimeError("tesseract is not installed")

    monkeypatch.setattr(main, "_ocr_image_bytes", boom)
    r = client.post("/analyze-image", files={"file": ("s.png", b"x")})
    assert r.status_code == 503


def test_image_without_text_is_422_not_safe(monkeypatch):
    monkeypatch.setattr(main, "_ocr_image_bytes", lambda _: "  \n ")
    r = client.post("/analyze-image", files={"file": ("s.png", b"x")})
    assert r.status_code == 422


def test_image_text_is_analysed(monkeypatch):
    monkeypatch.setattr(
        main, "_ocr_image_bytes",
        lambda _: "URGENT your SBI account is blocked.\nShare OTP 482913 now http://sbi-kyc.xyz",
    )
    r = client.post("/analyze-image", files={"file": ("s.png", b"x")})
    assert r.status_code == 200
    assert r.json()["classification"] in ("scam", "suspicious")


@pytest.mark.skipif(shutil.which("tesseract") is None, reason="tesseract binary not installed")
def test_image_real_ocr_reads_a_scam_screenshot():
    png = _png_with_text("URGENT: share your OTP now or your account is blocked")
    r = client.post("/analyze-image", files={"file": ("s.png", png, "image/png")})
    assert r.status_code == 200, r.text
    assert r.json()["classification"] != "safe"


# ── /analyze-voice ───────────────────────────────────────────────────────────

def test_voice_without_transcriber_is_503_not_safe(monkeypatch):
    async def none(*_a, **_k):
        return None

    monkeypatch.setattr(main, "transcribe_audio", none)
    r = client.post("/analyze-voice", files={"file": ("v.wav", b"RIFFxxxxWAVE" + b"\x00" * 64)})
    assert r.status_code == 503
    assert "classification" not in r.json()


def test_voice_silence_is_422(monkeypatch):
    async def silent(*_a, **_k):
        return ""

    monkeypatch.setattr(main, "transcribe_audio", silent)
    r = client.post("/analyze-voice", files={"file": ("v.wav", b"RIFFxxxxWAVE" + b"\x00" * 64)})
    assert r.status_code == 422


def test_voice_transcript_is_analysed(monkeypatch):
    async def said(*_a, **_k):
        return "This is the income tax department. Pay a processing fee immediately or face an arrest warrant."

    monkeypatch.setattr(main, "transcribe_audio", said)
    r = client.post("/analyze-voice", files={"file": ("v.m4a", b"\x00\x00\x00\x18ftypM4A " + b"\x00" * 64)})
    assert r.status_code == 200
    assert r.json()["classification"] in ("scam", "suspicious")


def test_voice_empty_and_oversize():
    assert client.post("/analyze-voice", files={"file": ("v.wav", b"")}).status_code == 400
    big = b"\x00" * (main.MAX_AUDIO_SIZE + 10)
    assert client.post("/analyze-voice", files={"file": ("v.wav", big)}).status_code == 413


@pytest.mark.parametrize(
    "head,name,expected",
    [
        (b"RIFF....WAVE", "x", ".wav"),
        (b"ID3\x04" + b"\x00" * 12, "x", ".mp3"),
        (b"\x00\x00\x00\x18ftypM4A ", "x", ".m4a"),
        (b"OggS" + b"\x00" * 12, "x", ".ogg"),
        (b"????????????????", "note.opus", ".opus"),
        (b"????????????????", "", ".m4a"),
    ],
)
def test_audio_extension_is_taken_from_the_bytes_first(head, name, expected):
    assert main._sniff_audio_extension(head, name) == expected


# ── /reputation ──────────────────────────────────────────────────────────────

def test_reputation_finds_a_reported_url_with_slashes():
    url = "http://Evil-Example.test/pay/now?x=1"
    r = client.post("/report", json={"indicator_type": "url", "indicator_value": url, "category": "Phishing"})
    assert r.status_code == 200
    # Exactly what the Flutter client sends: Uri.encodeComponent(value).
    from urllib.parse import quote

    r = client.get(f"/reputation/url/{quote(url, safe='')}")
    assert r.status_code == 200, r.text
    assert r.json()["report_count"] >= 1


def test_reputation_still_works_for_phone_and_upi():
    client.post("/report", json={"indicator_type": "upi", "indicator_value": "Scammer@okbank"})
    assert client.get("/reputation/upi/scammer%40okbank").json()["report_count"] >= 1
    assert client.get("/reputation/phone/%2B919999900001").status_code == 200


# ── /breach ──────────────────────────────────────────────────────────────────

def test_breach_lookup_percent_encodes_plus_addresses(monkeypatch):
    seen = {}

    class FakeResponse:
        status_code = 404

    class FakeClient:
        def __init__(self, *a, **k): ...
        async def __aenter__(self): return self
        async def __aexit__(self, *a): return False

        async def get(self, url, params=None, headers=None):
            seen["url"], seen["params"] = url, params
            return FakeResponse()

    monkeypatch.setattr(main.httpx, "AsyncClient", FakeClient)
    r = client.get("/breach", params={"email": "User+Tag@Example.com"})
    assert r.status_code == 200
    assert seen["params"] == {"email": "user+tag@example.com"}
    assert "?" not in seen["url"]  # the address must never be pasted into the URL by hand


# ── /scan-batch ──────────────────────────────────────────────────────────────

def _apk() -> bytes:
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as z:
        z.writestr("AndroidManifest.xml", "<manifest/>")
        z.writestr("classes.dex", "dex\n035\x00x")
    return buf.getvalue()


def test_scan_batch_one_failure_keeps_the_other_results(monkeypatch):
    real = main.analyze_apk_file
    calls = {"n": 0}

    async def flaky(path, size):
        calls["n"] += 1
        if calls["n"] == 1:
            raise RuntimeError("androguard blew up")
        return await real(path, size)

    monkeypatch.setattr(main, "analyze_apk_file", flaky)
    r = client.post("/scan-batch", files=[("files", ("a.apk", _apk())), ("files", ("b.apk", _apk()))])
    assert r.status_code == 200
    statuses = [x["status"] for x in r.json()["results"]]
    assert statuses == ["failed", "scanned"]


def test_stats_reports_yara_after_a_cold_start():
    assert client.get("/stats").json()["yara_rules_loaded"] == main.YARA_AVAILABLE
