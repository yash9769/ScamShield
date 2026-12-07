"""APK scanning: what the server reports for an app, and what it refuses.

Run:  cd server && python -m pytest test_apk_scan.py -q

No network: the uploads hold no web addresses, so no domain lookups run, and
VirusTotal and Safe Browsing are not configured in tests.
"""

import io
import zipfile

import pytest
from fastapi.testclient import TestClient
from lxml import etree

import main

main.limiter.enabled = False
client = TestClient(main.app)

ANDROID = "http://schemas.android.com/apk/res/android"

# A banking trojan's manifest: it reads SMS, and declares an accessibility
# service and a device-admin receiver. Those two are permissions on its own
# components, not <uses-permission> requests.
TROJAN_MANIFEST = f"""<manifest xmlns:android="{ANDROID}" package="com.fake.bank">
  <uses-permission android:name="android.permission.READ_SMS"/>
  <application>
    <service android:name=".Spy" android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE"/>
    <receiver android:name=".Admin" android:permission="android.permission.BIND_DEVICE_ADMIN"/>
  </application>
</manifest>"""


def _zip(files: dict) -> bytes:
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as z:
        for name, data in files.items():
            z.writestr(name, data)
    return buf.getvalue()


def _apk(tag: str = "", dex: bytes = b"dex\n035\x00") -> bytes:
    return _zip({"AndroidManifest.xml": "<manifest/>", "classes.dex": dex + tag.encode()})


class _ParsedTrojan:
    """What androguard returns for a built APK with TROJAN_MANIFEST. (It only
    reads binary manifests, which a test cannot write by hand.)"""

    def __init__(self, path):
        pass

    def get_permissions(self):
        return ["android.permission.READ_SMS", "android.permission.INTERNET"]

    def get_package(self):
        return "com.fake.bank"

    def is_signed(self):
        return True

    def get_certificates(self):
        return []

    def get_android_manifest_xml(self):
        return etree.fromstring(TROJAN_MANIFEST.encode())


@pytest.fixture(autouse=True)
def fresh_scan_cache():
    main._SCAN_CACHE.clear()
    yield
    main._SCAN_CACHE.clear()


def test_a_zip_that_is_not_an_app_is_refused():
    photos = _zip({"holiday.txt": "not an app"})
    r = client.post("/scan", files={"file": ("photos.apk", photos)})
    assert r.status_code == 400
    assert r.json()["detail"] == main.NOT_AN_APP

    r = client.post("/scan-batch", files=[("files", ("photos.apk", photos)),
                                          ("files", ("app.apk", _apk()))])
    assert [x["status"] for x in r.json()["results"]] == ["skipped", "scanned"]


def test_broken_and_empty_files_get_plain_messages():
    r = client.post("/scan", files={"file": ("a.apk", b"just some text")})
    assert (r.status_code, r.json()["detail"]) == (400, main.NOT_AN_APP)
    r = client.post("/scan", files={"file": ("a.apk", b"")})
    assert (r.status_code, r.json()["detail"]) == (400, "This file is empty.")


def test_the_points_breakdown_reaches_the_app_and_adds_up():
    r = client.post("/scan", files={"file": ("app.apk", _apk("breakdown"))})
    assert r.status_code == 200
    risk = r.json()["risk"]
    # The response model used to drop this field, so the app never drew it.
    assert risk["breakdown"], "the app's 'Risk score breakdown' needs this"
    assert risk["breakdown"][0]["category"] == "baseline"
    assert sum(b["points"] for b in risk["breakdown"]) == risk["score"]


def test_accessibility_service_and_device_admin_are_caught(monkeypatch):
    monkeypatch.setattr(main, "ANDROGUARD_AVAILABLE", True)
    monkeypatch.setattr(main, "AndroguardAPK", _ParsedTrojan, raising=False)
    r = client.post("/scan", files={"file": ("bank.apk", _apk("trojan"))})
    assert r.status_code == 200
    d = r.json()
    factors = " ".join(b["factor"] for b in d["risk"]["breakdown"])
    assert "BIND_ACCESSIBILITY_SERVICE" in factors
    assert "BIND_DEVICE_ADMIN" in factors
    assert d["risk"]["level"] == "CRITICAL"
    assert {"READ_SMS", "BIND_ACCESSIBILITY_SERVICE", "BIND_DEVICE_ADMIN"} <= set(
        d["androguard"]["dangerous_permissions"])
    # Shown in the app's permission list, where the highlights are drawn.
    assert "android.permission.BIND_ACCESSIBILITY_SERVICE" in d["androguard"]["permissions"]


def test_component_permissions_survive_an_unreadable_manifest():
    class Broken(_ParsedTrojan):
        def get_android_manifest_xml(self):
            raise ValueError("bad manifest")

    assert main._component_permissions(Broken("x")) == []
    assert main._component_permissions(_ParsedTrojan("x")) == [
        "android.permission.BIND_ACCESSIBILITY_SERVICE",
        "android.permission.BIND_DEVICE_ADMIN",
    ]


def test_xml_namespace_urls_are_not_counted_as_network_endpoints():
    dex = b"dex\n035\x00 http://schemas.android.com/apk/res/android http://www.w3.org/2000/svg "
    d = client.post("/scan", files={"file": ("app.apk", _apk("ns", dex=dex))}).json()
    assert d["secrets"]["urls"] == []
    assert not any(b["category"] == "network" for b in d["risk"]["breakdown"])


def _dex_with_url() -> bytes:
    return b"dex\n035\x00 https://pay-update.example/collect "


@pytest.fixture
def no_domain_lookups(monkeypatch):
    async def quiet(host):
        return {"domain": host, "newly_registered_or_unproven": False}
    monkeypatch.setattr(main, "domain_intel", quiet)


def test_a_refused_safe_browsing_key_is_not_reported_as_clean(monkeypatch, no_domain_lookups):
    async def refused(urls):
        return [{"url": u, "malicious": False, "checked": False,
                 "note": "Safe Browsing lookup failed (HTTP 403)."} for u in urls]

    monkeypatch.setattr(main, "GOOGLE_SAFE_BROWSING_KEY", "a-key-google-refuses")
    monkeypatch.setattr(main, "gsb_lookup_urls", refused)
    d = client.post("/scan", files={"file": ("app.apk", _apk("gsb403", dex=_dex_with_url()))}).json()
    sb = d["osint"]["safe_browsing"]
    assert sb["checked"] is False
    assert "could not check" in sb["note"] and "403" in sb["note"]


def test_safe_browsing_without_a_key_says_so(monkeypatch, no_domain_lookups):
    monkeypatch.setattr(main, "GOOGLE_SAFE_BROWSING_KEY", "")
    d = client.post("/scan", files={"file": ("app.apk", _apk("gsbnokey", dex=_dex_with_url()))}).json()
    sb = d["osint"]["safe_browsing"]
    assert sb["checked"] is False and "not set up" in sb["note"]


def test_safe_browsing_answer_is_reported_as_checked(monkeypatch, no_domain_lookups):
    async def answered(urls):
        return [{"url": u, "malicious": False, "checked": True} for u in urls]

    monkeypatch.setattr(main, "GOOGLE_SAFE_BROWSING_KEY", "a-working-key")
    monkeypatch.setattr(main, "gsb_lookup_urls", answered)
    d = client.post("/scan", files={"file": ("app.apk", _apk("gsbok", dex=_dex_with_url()))}).json()
    assert d["osint"]["safe_browsing"]["checked"] is True
    assert "note" not in d["osint"]["safe_browsing"]
