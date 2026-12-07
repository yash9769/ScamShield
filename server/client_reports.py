"""Wrong-answer reports and app error reports sent from the phone.

Pure helpers live here so they can be tested without a running server. The
endpoints are in main.py.

Privacy rules, because both of these carry text the user did not write for us:
  * Anything that looks like a personal identifier is masked before it is
    stored, even though the phone already masks it. Never trust the client.
  * Query strings are cut from links (they carry tokens and tracking ids).
  * Error reports hold no message text at all, only the error and a stack.
"""
import hashlib
import re

_EMAIL_OR_UPI = re.compile(r"[\w.+-]+@[\w-]+(?:\.[\w-]+)*")
_LONG_NUMBER = re.compile(r"(?<![\w])\+?\d(?:[\s-]?\d){8,}(?![\w])")
_URL = re.compile(r"https?://[^\s<>\"']+", re.I)
_SECRET = re.compile(r"(AIzaSy[0-9A-Za-z\-_]{30,}|sk-[A-Za-z0-9]{20,}|gsk_[A-Za-z0-9]{20,}|AKIA[A-Z0-9]{16})")


def _cut_query(match: "re.Match[str]") -> str:
    url = match.group(0)
    return re.split(r"[?#]", url, maxsplit=1)[0]


def redact(text: str) -> str:
    """Masks identifiers; keeps everything a detection rule could look at."""
    text = _SECRET.sub("[secret]", text)
    text = _URL.sub(_cut_query, text)
    text = _EMAIL_OR_UPI.sub("[id]", text)
    text = _LONG_NUMBER.sub("[number]", text)
    return text


def report_hash(text: str) -> str:
    """Same message reported twice is one report."""
    return hashlib.sha256(" ".join(text.split()).lower().encode()).hexdigest()


_STACK_NOISE = re.compile(r"0x[0-9a-fA-F]+|\b\d{4,}\b")


def error_fingerprint(error_type: str, stack: str) -> str:
    """Groups the same crash from many phones. Memory addresses and long
    numbers differ between runs, so they are ignored."""
    lines = [l.strip() for l in stack.splitlines() if l.strip()][:6]
    basis = error_type + "|" + "|".join(_STACK_NOISE.sub("#", l) for l in lines)
    return hashlib.sha256(basis.encode()).hexdigest()[:24]


def scrub_error_text(text: str, limit: int) -> str:
    """Error messages sometimes embed the data being processed."""
    return redact(text)[:limit]
