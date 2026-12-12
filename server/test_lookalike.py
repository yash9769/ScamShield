"""Look-alike web addresses. The same cases are in test/lookalike_domains_test.dart."""
import pytest

import lookalike as L

FAKES = [
    ("micrisoft.com/otpaccess", "lookalike"),
    ("https://micrisoft.com/otpaccess", "lookalike"),
    ("http://paypa1-secure.com/login", "lookalike"),
    ("amaz0n-support.com", "lookalike"),
    ("g00gle.com", "lookalike"),
    ("netf1ix.com/billing", "lookalike"),
    ("hdfcbank.verify-login.top/kyc", "subdomain"),
    ("sbi.co.in.verify-login.top/kyc", "subdomain"),
    ("sbi-kyc-update.in", "brand_name"),
    ("netflix-billing.xyz", "brand_name"),
    ("paytm-refund.online", "brand_name"),
]
REAL = [
    "microsoft.com", "https://www.microsoft.com/otp", "mail.google.com", "www.sbi.co.in",
    "onlinesbi.sbi", "amazon.in/orders", "paytm.com", "flipkart.com", "applebees.com",
    "youtube.com", "facebook.com", "wa.me/91999", "bit.ly/abc", "incometax.gov.in",
    "support@gmail.com", "example.com", "Hello, call me on 9999999999. See you at 5.30 pm.",
    "The meeting is on Friday, e.g. in room 5.", "amazonia.com",
    "https://kotk.in/KOTAKD/JjHjrz",
]


@pytest.mark.parametrize("text,kind", FAKES)
def test_fakes_are_caught(text, kind):
    hits = L.find_lookalikes(text)
    assert hits, text
    assert hits[0]["kind"] == kind, hits


@pytest.mark.parametrize("text", REAL)
def test_real_sites_and_plain_text_are_left_alone(text):
    assert L.find_lookalikes(text) == [], text


def test_registrable_domain():
    assert L.registrable("a.b.sbi.co.in") == "sbi.co.in"
    assert L.registrable("www.evil.com") == "evil.com"
