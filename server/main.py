# server/main.py — ScamShield API v3.0
# Every feature the app promises is implemented here end-to-end with real keys.

import asyncio
import base64
import hashlib
import hmac
import io
import ipaddress
import json
import logging
import os
import re
import sqlite3
import tempfile
import zipfile
from collections import OrderedDict
from datetime import datetime, timezone
from enum import Enum
from pathlib import Path
from typing import List, Optional
from urllib.parse import urlparse

import httpx
import phone_lookup
from dotenv import load_dotenv
from fastapi import FastAPI, File, HTTPException, Request, UploadFile
from fastapi.responses import FileResponse
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field, field_validator
from slowapi import Limiter, _rate_limit_exceeded_handler
from slowapi.errors import RateLimitExceeded
from slowapi.util import get_remote_address

# ── Environment ────────────────────────────────────────────────────────────────
load_dotenv()
GEMINI_API_KEY           = os.getenv("GEMINI_API_KEY", "")
GROQ_API_KEY             = os.getenv("GROQ_API_KEY", "")
VIRUSTOTAL_API_KEY       = os.getenv("VIRUSTOTAL_API_KEY", "")
GOOGLE_SAFE_BROWSING_KEY = os.getenv("GOOGLE_SAFE_BROWSING_API_KEY", "")
ABUSEIPDB_API_KEY        = os.getenv("ABUSEIPDB_API_KEY", "")
XPOSEDORNOT_API_KEY      = os.getenv("XPOSEDORNOT_API_KEY", "")
LOG_LEVEL                = os.getenv("LOG_LEVEL", "INFO")
RATE_LIMIT_ENABLED       = os.getenv("RATE_LIMIT_ENABLED", "true").lower() != "false"
ADMIN_API_KEY            = os.getenv("ADMIN_API_KEY", "")
# Data retention for the audit-log table (DPDP data-minimisation control).
# Unset/blank = no automatic cleanup (operator has not defined a retention
# policy yet); this code does not invent a default period. See
# DPDP_COMPLIANCE.md for the product decision this is pending on.
AUDIT_LOG_RETENTION_DAYS = os.getenv("AUDIT_LOG_RETENTION_DAYS", "").strip()
if not ADMIN_API_KEY:
    import sys
    # Only "pytest" actually being the importing process is accepted here —
    # NOT a bare CI env var, which can be present on real staging/production
    # hosts (many CI/CD platforms set CI=true at deploy time too) and would
    # previously have silently activated a hardcoded, publicly-known admin
    # key (server/main.py history; also hardcoded client-side in
    # static/dashboard.html). A stray CI or PYTEST_CURRENT_TEST env var on a
    # real deployment no longer bypasses the requirement below.
    if "pytest" in sys.modules:
        ADMIN_API_KEY = "scamshield_admin_sec_key_2026"
        logging.getLogger("scamshield").warning(
            "ADMIN_API_KEY not set; using the hardcoded test-only fallback "
            "because this process was imported under pytest. This fallback "
            "MUST NOT be reachable outside test runs."
        )
    else:
        raise ValueError("ADMIN_API_KEY environment variable is required and must not be empty.")

# Resolve effective AI key and provider
_groq_key = GROQ_API_KEY or (GEMINI_API_KEY if GEMINI_API_KEY.startswith("gsk_") else "")
_use_groq  = bool(_groq_key)

async def verify_admin_auth(request: Request):
    auth_header = request.headers.get("Authorization", "")
    api_key_header = request.headers.get("X-Admin-Key", "")
    
    token = ""
    if auth_header.startswith("Bearer "):
        token = auth_header[7:].strip()
    elif api_key_header:
        token = api_key_header.strip()

    if not token or not hmac.compare_digest(token, ADMIN_API_KEY):
        raise HTTPException(
            status_code=401,
            detail="Unauthorized: Admin authentication required via 'Authorization: Bearer <token>' or 'X-Admin-Key' header."
        )

logging.basicConfig(level=getattr(logging, LOG_LEVEL, logging.INFO))
logger = logging.getLogger("scamshield")
# httpx logs every request URL at INFO, and the Safe Browsing key travels in the
# query string, so that would write the API key into the host's logs.
logging.getLogger("httpx").setLevel(logging.WARNING)
logging.getLogger("httpcore").setLevel(logging.WARNING)

BASE_DIR        = Path(__file__).resolve().parent
MAX_TEXT_LENGTH = 10_000

# ── SQLite Audit Logger ───────────────────────────────────────────────────────
DB_PATH = BASE_DIR / "server_audit.db"

def init_audit_db():
    try:
        conn = sqlite3.connect(str(DB_PATH))
        cur = conn.cursor()
        cur.execute("""
            CREATE TABLE IF NOT EXISTS audit_logs (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                timestamp DATETIME DEFAULT CURRENT_TIMESTAMP,
                event_type TEXT,
                target TEXT,
                risk_score INTEGER,
                risk_level TEXT
            )
        """)
        conn.commit()
        conn.close()
    except Exception as e:
        logger.warning(f"Audit DB init error: {e}")

def log_audit_event(event_type: str, target: str, risk_score: int, risk_level: str):
    try:
        clean_target = re.sub(
            r"(AIzaSy[0-9A-Za-z\-_]{30,}|sk-[a-zA-Z0-9]{20,}|AKIA[A-Z0-9]{16}|bearer\s+[a-zA-Z0-9\._\-]+)",
            "[REDACTED_SECRET]",
            str(target),
            flags=re.IGNORECASE
        )
        conn = sqlite3.connect(str(DB_PATH))
        cur = conn.cursor()
        cur.execute("""
            INSERT INTO audit_logs (event_type, target, risk_score, risk_level)
            VALUES (?, ?, ?, ?)
        """, (event_type, clean_target[:150], risk_score, risk_level))
        conn.commit()
        conn.close()
    except Exception as e:
        logger.warning(f"Audit log error: {e}")

def cleanup_audit_logs() -> int:
    """Deletes audit_logs rows older than AUDIT_LOG_RETENTION_DAYS.

    No-op (returns 0) if no retention period has been configured — this
    function does not invent a default period; see AUDIT_LOG_RETENTION_DAYS
    above and DPDP_COMPLIANCE.md.
    """
    if not AUDIT_LOG_RETENTION_DAYS:
        return 0
    try:
        days = int(AUDIT_LOG_RETENTION_DAYS)
    except ValueError:
        logger.warning(f"Ignoring invalid AUDIT_LOG_RETENTION_DAYS={AUDIT_LOG_RETENTION_DAYS!r}")
        return 0
    if days <= 0:
        return 0
    try:
        conn = sqlite3.connect(str(DB_PATH))
        cur = conn.cursor()
        cur.execute(
            f"DELETE FROM audit_logs WHERE timestamp < datetime('now', '-{days} days')"
        )
        deleted = cur.rowcount
        conn.commit()
        conn.close()
        if deleted:
            logger.info(f"Audit log retention cleanup: removed {deleted} row(s) older than {days} days.")
        return deleted
    except Exception as e:
        logger.warning(f"Audit log cleanup error: {e}")
        return 0

init_audit_db()
cleanup_audit_logs()

# ── Community scam reporting ─────────────────────────────────────────────────
# A lightweight crowdsourced reputation signal: users can flag a phone
# number/URL/domain as a scam, and other users can check whether it's been
# reported before engaging with it (answering a call, opening a link, paying
# a UPI handle from a QR code). Deliberately NOT wired into the automated
# risk-scoring pipeline — a single anonymous report is trivial to fabricate,
# so REPORT_THRESHOLD_FOR_SIGNAL gates when a report is surfaced as a real
# signal rather than acted on after just one submission.
REPORT_THRESHOLD_FOR_SIGNAL = 3

def init_scam_reports_db():
    try:
        conn = sqlite3.connect(str(DB_PATH))
        cur = conn.cursor()
        cur.execute("""
            CREATE TABLE IF NOT EXISTS scam_reports (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                indicator_type TEXT NOT NULL,
                indicator_value TEXT NOT NULL,
                category TEXT,
                report_count INTEGER NOT NULL DEFAULT 0,
                first_reported DATETIME DEFAULT CURRENT_TIMESTAMP,
                last_reported DATETIME DEFAULT CURRENT_TIMESTAMP,
                UNIQUE(indicator_type, indicator_value)
            )
        """)
        # Verdict feedback: "was this call right?" answers from the scan result
        # screen. Deliberately anonymous and content-free — a SHA-256 of the
        # analysed text is stored instead of the text, which is enough to
        # collapse duplicate votes on the same message without the server ever
        # holding someone's SMS.
        cur.execute("""
            CREATE TABLE IF NOT EXISTS verdict_feedback (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                content_hash TEXT NOT NULL,
                classification TEXT NOT NULL,
                risk_score INTEGER NOT NULL,
                agreement TEXT NOT NULL,
                note TEXT,
                created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
                UNIQUE(content_hash, agreement)
            )
        """)
        cur.execute(
            "CREATE INDEX IF NOT EXISTS idx_feedback_created ON verdict_feedback(created_at)"
        )
        # "Report a wrong answer": the message text itself, sent only when the
        # user reviews it and taps Send. Identifiers are masked on arrival.
        cur.execute("""
            CREATE TABLE IF NOT EXISTS wrong_answer_reports (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                report_hash TEXT NOT NULL UNIQUE,
                text TEXT NOT NULL,
                shown TEXT NOT NULL,
                risk_score INTEGER NOT NULL,
                expected TEXT NOT NULL,
                note TEXT,
                source TEXT,
                status TEXT NOT NULL DEFAULT 'new',
                created_at DATETIME DEFAULT CURRENT_TIMESTAMP
            )
        """)
        # App crashes and errors, grouped by fingerprint.
        cur.execute("""
            CREATE TABLE IF NOT EXISTS client_errors (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                fingerprint TEXT NOT NULL UNIQUE,
                error_type TEXT NOT NULL,
                message TEXT,
                stack TEXT,
                app_version TEXT,
                platform TEXT,
                occurrences INTEGER NOT NULL DEFAULT 1,
                first_seen DATETIME DEFAULT CURRENT_TIMESTAMP,
                last_seen DATETIME DEFAULT CURRENT_TIMESTAMP
            )
        """)
        conn.commit()
        conn.close()
    except Exception as e:
        logger.warning(f"Scam reports DB init error: {e}")

init_scam_reports_db()

def _normalize_indicator(indicator_type: str, value: str) -> str:
    """Normalizes a reported indicator so the same number/URL always maps to
    one row regardless of formatting (dashes/spaces/country-code prefix in a
    phone number, casing in a domain/URL)."""
    value = value.strip()
    if indicator_type == "upi":
        # UPI handles are case-insensitive and frequently pasted with stray
        # spaces from a QR payload.
        return value.lower().replace(" ", "")
    if indicator_type == "phone":
        digits = re.sub(r"\D", "", value)
        # Collapse +91XXXXXXXXXX / 91XXXXXXXXXX / 0XXXXXXXXXX down to the bare
        # 10-digit number, so the same real-world number reported with a
        # different prefix still lands on the same reputation record.
        if len(digits) == 12 and digits.startswith("91"):
            digits = digits[2:]
        elif len(digits) == 11 and digits.startswith("0"):
            digits = digits[1:]
        return digits
    return value.lower()

MAX_APK_SIZE    = 100 * 1024 * 1024
MAX_BATCH_FILES = 20

# ── AI providers ──────────────────────────────────────────────────────────────
# Groq, NVIDIA, Cerebras and Gemini, tried in that order (AI_PROVIDER_ORDER).
# See ai_providers.py for the chain, the verdict cache and the "only when
# unsure" rule that keep the server inside the free tiers.
import ai_providers  # noqa: E402
import lexicon_rules  # noqa: E402
import lookalike  # noqa: E402
import client_reports  # noqa: E402

GROQ_AVAILABLE   = _use_groq   # Groq also does voice-note transcription
GEMINI_AVAILABLE = False
gemini_client    = None
genai_types      = None

_gemini_key = GEMINI_API_KEY if GEMINI_API_KEY and not GEMINI_API_KEY.startswith("gsk_") else ""
if _gemini_key:
    try:
        from google import genai
        from google.genai import types as genai_types
        gemini_client    = genai.Client(api_key=_gemini_key)
        GEMINI_AVAILABLE = True
    except ImportError:
        logger.warning("[ScamShield] google-genai not installed; Gemini disabled.")

GEMINI_MODELS = ai_providers.models_for("gemini")


async def _gemini_call(model: str, system: str, user: str, timeout: float) -> str:
    resp = await asyncio.to_thread(
        gemini_client.models.generate_content,
        model=model,
        contents=user,
        config=genai_types.GenerateContentConfig(
            system_instruction=system,
            response_mime_type="application/json",
            temperature=0.1,
        ),
    )
    return resp.text or ""


AI_PROVIDERS = ai_providers.build_providers(gemini_call=_gemini_call if gemini_client else None)
AI_CACHE     = ai_providers.default_cache()
AI_AVAILABLE = any(p.configured for p in AI_PROVIDERS)
if AI_AVAILABLE:
    logger.info("[ScamShield] AI providers: %s (mode: %s)",
                ", ".join(p.label for p in AI_PROVIDERS if p.configured), ai_providers.ai_mode())
else:
    logger.warning("[ScamShield] No AI key set (GROQ/NVIDIA/CEREBRAS/GEMINI) — rule engine only.")

# ── Androguard ─────────────────────────────────────────────────────────────────
try:
    from androguard.core.apk import APK as AndroguardAPK
    ANDROGUARD_AVAILABLE = True
except ImportError:
    ANDROGUARD_AVAILABLE = False
    logger.warning("androguard not installed — manifest parsing disabled.")

# ── YARA ───────────────────────────────────────────────────────────────────────
try:
    import yara
    YARA_AVAILABLE = True
except ImportError:
    YARA_AVAILABLE = False
    logger.warning("yara-python not installed — YARA matching disabled.")

# ── Rate limiter ───────────────────────────────────────────────────────────────
limiter = Limiter(key_func=get_remote_address, enabled=RATE_LIMIT_ENABLED)

# ── FastAPI app ────────────────────────────────────────────────────────────────
app = FastAPI(title="ScamShield API", version="3.0.0")
app.state.limiter = limiter
app.add_exception_handler(RateLimitExceeded, _rate_limit_exceeded_handler)
app.add_middleware(
    CORSMiddleware,
    allow_origins=os.getenv("ALLOWED_ORIGINS", "*").split(","),
    allow_credentials=False,
    # DELETE is needed by the account-erasure endpoint in accounts.py.
    allow_methods=["GET", "POST", "DELETE", "OPTIONS"],
    allow_headers=["*"],
)

# ── Accounts, cross-device sync and family protection ─────────────────────────
# Kept in its own module: it is the only stateful, authenticated surface in an
# otherwise stateless analysis API, and it owns its own database.
from accounts import init_accounts_db, router as accounts_router  # noqa: E402

init_accounts_db()
app.include_router(accounts_router)

# ── Pydantic models ────────────────────────────────────────────────────────────
class ScamClassification(str, Enum):
    safe       = "safe"
    suspicious = "suspicious"
    scam       = "scam"

class IconCategory(str, Enum):
    financial    = "financial"
    link         = "link"
    urgency      = "urgency"
    suspicious   = "suspicious"
    manipulation = "manipulation"
    safe         = "safe"

class DetectionReason(BaseModel):
    label: str
    description: str
    scoreContribution: int
    iconCategory: IconCategory

class AnalysisResult(BaseModel):
    classification: ScamClassification
    riskScore: int
    reasons: List[DetectionReason]
    summary: str
    aiPowered: bool = True

class AnalysisRequest(BaseModel):
    text: str

    @field_validator("text")
    @classmethod
    def validate_text(cls, v: str) -> str:
        if len(v) > MAX_TEXT_LENGTH:
            raise ValueError(f"text exceeds {MAX_TEXT_LENGTH} characters")
        return v

class UrlCheckRequest(BaseModel):
    urls: List[str]

    @field_validator("urls")
    @classmethod
    def validate_urls(cls, v: List[str]) -> List[str]:
        if len(v) > 50:
            raise ValueError("max 50 URLs per request")
        return v

class RiskInfo(BaseModel):
    level: str
    score: int
    details: List[str]
    # Points per finding, drawn as "Risk score breakdown" in the app.
    breakdown: List[dict] = []

class FileInfo(BaseModel):
    md5: str
    sha1: str
    sha256: str
    size: int

class ScanResult(BaseModel):
    scan_mode: str = "server"
    cached: bool   = False
    risk: RiskInfo
    ai_explanation: str
    file_info: FileInfo
    androguard: dict
    secrets: dict
    yara: dict
    osint: dict

class Breach(BaseModel):
    name: str
    domain: str
    date: str
    dataClasses: List[str]

class BreachResponse(BaseModel):
    email: str
    exposed: bool
    breachCount: int
    breaches: List[Breach]
    source: str = "XposedOrNot"
    checkedAt: str

class ScamReportType(str, Enum):
    phone  = "phone"
    url    = "url"
    domain = "domain"
    # A UPI payee handle (name@bank). Reported and looked up at the moment of
    # payment, which is the highest-stakes point in an Indian payment scam.
    upi    = "upi"

class ScamReportRequest(BaseModel):
    indicator_type: ScamReportType
    indicator_value: str = Field(..., min_length=3, max_length=500)
    category: Optional[str] = Field(default=None, max_length=100)

    @field_validator("indicator_value")
    @classmethod
    def _not_blank(cls, v: str) -> str:
        v = v.strip()
        if not v:
            raise ValueError("indicator_value must not be blank")
        return v

class ScamReportResponse(BaseModel):
    indicator_type: str
    indicator_value: str
    report_count: int
    category: Optional[str] = None

class ReputationResponse(BaseModel):
    indicator_type: str
    indicator_value: str
    reported: bool
    report_count: int
    category: Optional[str] = None
    first_reported: Optional[str] = None
    last_reported: Optional[str] = None
    # Optional outside check (phone numbers only, only when a key is set).
    external_provider: Optional[str] = None
    external_score: Optional[int] = None
    external_flags: List[str] = []
    external_flagged: bool = False

class VerdictAgreement(str, Enum):
    # The verdict was right.
    correct        = "correct"
    # Flagged as a scam but the user knows it is legitimate.
    false_positive = "false_positive"
    # Called safe (or too low) but the user knows it was a scam.
    missed         = "missed"

class VerdictFeedbackRequest(BaseModel):
    """A vote on a verdict the app just produced.

    `content_hash` is a client-computed SHA-256 of the analysed text. The text
    itself is never sent: the hash exists only so repeat votes on the same
    message collapse into one, and it is not reversible into the message.
    """
    content_hash: str = Field(..., min_length=64, max_length=64)
    classification: ScamClassification
    risk_score: int = Field(..., ge=0, le=100)
    agreement: VerdictAgreement
    note: Optional[str] = Field(default=None, max_length=280)

    @field_validator("content_hash")
    @classmethod
    def _is_sha256_hex(cls, v: str) -> str:
        v = v.strip().lower()
        if not re.fullmatch(r"[0-9a-f]{64}", v):
            raise ValueError("content_hash must be a hex SHA-256 digest")
        return v

class VerdictFeedbackResponse(BaseModel):
    recorded: bool
    total_feedback: int

class VerdictAccuracyResponse(BaseModel):
    """Aggregate only — no per-report rows are ever exposed here."""
    days: int
    total: int
    correct: int
    false_positives: int
    missed: int
    accuracy_percent: float
    by_classification: dict

# ── AI prompt (every provider) ──────────────────────────────────────────────────────────────
SYSTEM_PROMPT = """You are ScamShield, an elite cybersecurity AI specialising in scam, phishing, and fraud detection.

Analyse the message and return ONLY a JSON object with this exact structure:
{
  "classification": "safe" | "suspicious" | "scam",
  "riskScore": <integer 0-100>,
  "summary": "<2-3 sentence plain-English verdict>",
  "aiPowered": true,
  "reasons": [
    {
      "label": "<short title>",
      "description": "<detailed explanation of this specific signal>",
      "scoreContribution": <integer 0-40>,
      "iconCategory": "financial"|"link"|"urgency"|"suspicious"|"manipulation"|"safe"
    }
  ]
}

Scoring:
  0-29   → safe        (no meaningful threat signals)
  30-64  → suspicious  (concerning but inconclusive)
  65-100 → scam        (high-confidence fraud)

Detect: financial lures (bank/OTP/KYC/UPI/PIN/CVV), urgency/pressure tactics, prize/lottery fraud,
phishing links (shortened URLs, look-alike domains), authority impersonation (IRS/RBI/police/Microsoft),
psychological manipulation, OTP sharing requests, investment/job fraud, romance scams,
delivery fee fraud, fake order confirmation, credential harvesting.

How to judge:
- A scam asks the reader to DO something risky: open a link, call or reply to a number, share an
  OTP/PIN/CVV/password, pay a fee, send money, install an app, or move to another chat. Judge the
  message by what it asks the reader to do and who it claims to be.
- Genuine bank, delivery, tax and shopping messages also mention OTPs, refunds, debits and orders.
  A message that only informs, that tells the reader NOT to share an OTP, or that gives an OTP to
  show the delivery agent at the door, is normally safe.
- A money request from someone who seems to know the reader is suspicious (30-64), not a scam,
  unless it also shows scam signs such as a new number, an emergency, secrecy or pressure.
- A date or the word "today" alone is not urgency.

Be specific — quote exact phrases from the message. If safe, explain why.
Return ONLY raw JSON — no markdown, no explanation text."""

# ── JSON extractor ─────────────────────────────────────────────────────────────
def extract_json(text: str) -> dict:
    try:
        return json.loads(text)
    except json.JSONDecodeError:
        pass
    m = re.search(r"```(?:json)?\s*([\s\S]*?)\s*```", text)
    if m:
        try:
            return json.loads(m.group(1))
        except json.JSONDecodeError:
            pass
    m = re.search(r"\{[\s\S]*\}", text)
    if m:
        return json.loads(m.group(0))
    raise ValueError(f"No JSON in response: {text[:200]}")

# ── AI analysis pipeline ──────────────────────────────────────────────────────
def _ai_data_to_result(data: dict) -> AnalysisResult:
    """Validates a model's JSON into an AnalysisResult. Raises on anything that
    does not fit, so the chain moves on to the next provider."""
    data = dict(data)
    data["riskScore"] = max(0, min(100, int(data.get("riskScore", 0))))
    data["aiPowered"] = True
    valid = {c.value for c in IconCategory}
    reasons = []
    for r in data.get("reasons") or []:
        if not isinstance(r, dict):
            continue
        r = dict(r)
        if r.get("iconCategory") not in valid:
            r["iconCategory"] = "suspicious"
        try:
            r["scoreContribution"] = max(0, min(100, int(r.get("scoreContribution", 0))))
        except (TypeError, ValueError):
            r["scoreContribution"] = 0
        reasons.append(r)
    data["reasons"] = reasons
    # The score decides the label, not the model's own word for it, so the
    # bands in the prompt are what the user actually sees.
    score = data["riskScore"]
    data["classification"] = "scam" if score >= 65 else "suspicious" if score >= 30 else "safe"
    return AnalysisResult(**data)


def _parse_ai_reply(raw: str) -> dict:
    return _ai_data_to_result(extract_json(raw)).model_dump(mode="json")


AI_CHAIN = ai_providers.AIChain(
    AI_PROVIDERS,
    SYSTEM_PROMPT,
    _parse_ai_reply,
    budget_seconds=ai_providers.default_budget(),
)


async def analyze_text(text: str) -> AnalysisResult:
    """The one verdict pipeline behind /analyze, /analyze-voice and
    /analyze-image: rules first, then the cache, then the AI chain only when
    the rules are not already sure, and the rules' answer if no AI can help."""
    rules = heuristic_analyze(text)
    if not AI_CHAIN.configured or not ai_providers.needs_ai(rules.riskScore):
        return rules

    key = ai_providers.cache_key(text)
    cached = AI_CACHE.get(key)
    if cached is not None:
        return AnalysisResult(**cached)

    outcome = await AI_CHAIN.analyze(text)
    if outcome.data is None:
        if outcome.tried:
            logger.warning("AI chain gave no verdict (tried %s); using rules.", ", ".join(outcome.tried))
        return rules
    logger.info("AI verdict from %s:%s", outcome.provider, outcome.model)
    AI_CACHE.put(key, outcome.data)
    return AnalysisResult(**outcome.data)


# ── Heuristic fallback (comprehensive keyword engine) ─────────────────────────
FINANCIAL_KW = [
    'bank', 'account', 'otp', 'pin', 'password', 'credit card', 'debit card',
    'transaction', 'transfer', 'wire', 'payment', 'wallet', 'kyc', 'verify your account',
    'aadhaar', 'pan card', 'upi', 'ifsc', 'cvv', 'neft', 'rtgs', 'net banking', 'atm',
    'social security', 'ssn', 'bank details', 'account number', 'routing number',
    'card number', 'expiry date', 'billing',
]
PRIZE_KW = [
    'win', 'winner', 'lottery', 'prize', 'reward', 'congratulations', 'selected',
    'gift card', 'voucher', 'free money', 'jackpot', 'lucky draw', 'cash prize',
    'you have been chosen', 'claim your prize', 'you won', 'kbc',
]
URGENCY_KW = [
    'urgent', 'immediately', 'act now', 'limited time', 'expires', 'final notice',
    'last chance', 'within 24 hours', 'suspended', 'blocked', 'terminated',
    'action required', 'verify now', 'confirm now', 'do not ignore', 'deadline',
    'account will be closed', 'legal action', 'arrest warrant', 'overdue',
]
IMPERSONATION_KW = [
    'irs', 'income tax', 'cbi', 'police', 'court notice', 'fbi', 'interpol',
    'microsoft support', 'apple support', 'amazon prime', 'paypal security',
    'whatsapp team', 'rbi', 'sebi', 'customs department', 'social security administration',
]
MANIPULATION_KW = [
    # Not "do not share" / "never share": that is the warning every genuine
    # bank OTP SMS carries, and counting it flagged real OTPs as suspicious.
    'click here', 'click now', 'tap here',
    'call us immediately', 'call now', 'trust us', 'guaranteed', 'risk free',
    'no cost', 'secret', 'confidential', 'exclusive offer', 'only for you',
    'keep this confidential', 'do not tell anyone',
]
INVESTMENT_KW = [
    'guaranteed returns', 'double your money', 'crypto investment', 'forex trading',
    'binary options', '1000% profit', 'passive income', 'work from home earn',
    'mlm', 'pyramid', 'referral bonus', 'get rich', 'financial freedom',
]
SUSPICIOUS_KW = [
    'click', 'download', 'install', 'open attachment', 'verify your identity',
    'update your information', 'confirm your details', 'login to your account',
    'via the link', 'link below', 'following link',
]

URL_RE       = re.compile(r'https?://[^\s]+', re.IGNORECASE)
SHORT_URL_RE = re.compile(
    r'\b(bit\.ly|tinyurl\.com|goo\.gl|t\.co|ow\.ly|buff\.ly|is\.gd|rb\.gy|cutt\.ly|tiny\.cc|adf\.ly)[^\s]*',
    re.IGNORECASE)
OTP_RE   = re.compile(r'otp[\s:is]*\d{4,8}', re.IGNORECASE)
# Asking for the code, as opposed to delivering it. "Share OTP 482913 with
# our agent" is a request; "Your OTP is 551203. Do not share it" is a bank
# delivering a code and warning you, and must not score as a scam.
OTP_REQUEST_RE = re.compile(
    r'\b(share|send|tell|forward|give|provide|read\s+out|reply\s+with)\b[^.]{0,40}\b(otp|code|pin)\b'
    r'|\b(otp|code)\b[^.]{0,30}\b(to|with)\s+(our|the|this)\s+(agent|executive|officer|representative|number)\b',
    re.IGNORECASE)
# Threats to cut a service off: the electricity / SIM / gas bill scam.
DISCONNECTION_RE = re.compile(
    r'\b(electricity|power|light|gas|water|connection|sim|mobile number|number|service)\b[^.]{0,50}'
    r'\b(disconnect\w*|cut\s+off|be\s+cut|deactivat\w*|be\s+blocked|suspend\w*)\b'
    r'|\b(disconnect\w*|deactivat\w*)\b[^.]{0,40}\b(tonight|today|within)\b',
    re.IGNORECASE)
# The "digital arrest" scam: a caller posing as the CBI, police or customs
# keeps the person on a video call until they move money to a "safe account".
DIGITAL_ARREST_RE = re.compile(r'\bdigital\s+arrest\b|\bunder\s+(digital\s+)?arrest\b', re.IGNORECASE)
AUTHORITY_RE = re.compile(
    r'\b(cbi|cyber\s*crime(\s+branch)?|police|customs|narcotics|enforcement\s+directorate|trai|income\s+tax|supreme\s+court|rbi)\b',
    re.IGNORECASE)
OFFICIAL_DEMAND_RE = re.compile(
    r'\bsafe\s+account\b'
    r'|\b(transfer|send|deposit)\b[^.]{0,40}\b(money|amount|funds|savings)\b'
    r'|\bstay\s+on\s+(the\s+)?(video\s+)?call\b',
    re.IGNORECASE)
# Money demanded up front to release a prize, loan, parcel or job.
ADVANCE_FEE_RE = re.compile(
    r'\b(processing|registration|clearance|release|delivery|activation|verification|customs)\s+(fee|fees|charge|charges)\b'
    r'|\b(pay|deposit|transfer|send)\b[^.]{0,30}\b(fee|charges?|tax|gst)\b[^.]{0,30}\b(to\s+)?(claim|release|receive|activate|unlock)\b',
    re.IGNORECASE)


_NEGATION_RE = re.compile(r"\b(never|not|don't|dont|do\s+not)\s*$", re.IGNORECASE)


def _asks_for_otp(text: str) -> bool:
    """True when the message asks for a code, ignoring negated forms like
    "never share this code" that genuine OTP messages use as a warning."""
    for m in OTP_REQUEST_RE.finditer(text):
        if not _NEGATION_RE.search(text[max(0, m.start() - 12):m.start()]):
            return True
    return False


def _keyword_hits(keywords: list, lower: str) -> list:
    """Whole-word matches only: a substring test let "pin" fire inside
    "shipping" and "win" inside "window"."""
    return [k for k in keywords if re.search(r'(?<![a-z0-9])' + re.escape(k) + r'(?![a-z0-9])', lower)]


PHONE_RE = re.compile(r'(\+?\d[\d\s\-(.)]{7,}\d)')

# ── Patterns added from a corpus of realistic Indian scam messages ───────────
# (kept identical to lib/services/scam_detector.dart; server/message_corpus.json
# is the shared test set that checks both)
_EARNINGS_RE = re.compile(r'\bearn\b.{0,40}\b(per|a|every)\s+(day|week)\b|\bearn\b.{0,40}\b(daily|weekly)\b|\b(task|registration)\s+deposit\b|\b(like|rate|rating)\b.{0,30}\b(videos?|hotels?|products?|reviews?)\b.{0,40}\bearn\b', re.IGNORECASE)
_MISTAKE_RE = re.compile(r'\bby\s+(a\s+)?mistake\b.{0,80}\b(send|return|refund|transfer|give)\b.{0,30}\bback\b', re.IGNORECASE)
_APK_RE = re.compile(r'\.apk\b', re.IGNORECASE)
_INSTALL_RE = re.compile(r'\b(install|download)\b.{0,25}\b(app|apk)\b', re.IGNORECASE)
_REMOTE_RE = re.compile(r'\b(anydesk|teamviewer|quicksupport|rustdesk|airdroid|alpemix|aweray)\b', re.IGNORECASE)
_REWARD_RE = re.compile(r'\b(claim|redeem|scratch)\b.{0,40}\b(reward|gift|prize|cashback|iphone)\b|\b(scratch|claim)\s+now\b|\byou\s+(have\s+)?won\b.{0,40}\b(iphone|gift|rs|lakh|prize)', re.IGNORECASE)
_INVEST_RE = re.compile(r'\b\d{3,4}\s*%\s*(guaranteed\s+)?(returns?|profit)\b|\bguaranteed\s+returns?\b|\bdoubl\w*\b.{0,25}\b(money|btc|bitcoin|crypto|investment|offer)\b|\b(vip|premium)\s+(stock|trading|signal|tips?)\s+(group|channel)\b|\b(send|deposit)\b.{0,30}\b(btc|bitcoin|eth|usdt)\b', re.IGNORECASE)
_EMERGENCY_A_RE = re.compile(r'\b(stuck|stranded)\b.{0,30}\b(abroad|airport|hospital|foreign)\b|\blost\s+my\s+(wallet|phone|passport)\b|\bin\s+(a\s+)?hospital\b', re.IGNORECASE)
_EMERGENCY_B_RE = re.compile(r'\b(send|transfer|pay)\b.{0,30}\b(rs\.?|₹|upi|money|\d{3,})', re.IGNORECASE)
_LOCK_RE = re.compile(r'\b(account|netbanking|net\s+banking|card|wallet|upi|kyc)\b.{0,40}\b(locked|blocked|suspended|deactivated|frozen|expired|pending)\b', re.IGNORECASE)
_REFUND_RE = re.compile(r'\brefund\b.{0,60}\b(pending|approved|on\s+hold|credited)\b|\b(pending|approved)\b.{0,30}\brefund\b', re.IGNORECASE)
_DELIVERED_OTP_RE = re.compile(r"\b(otp|code|password)\b.{0,60}\bis\s+\d{4,8}\b|\b\d{4,8}\s+is\s+(your|the)\b", re.IGNORECASE)
_DO_NOT_SHARE_RE = re.compile(r"\b(do\s+not|never|don'?t)\s+share\b", re.IGNORECASE)

def heuristic_analyze(text: str) -> AnalysisResult:
    lower   = text.lower()
    reasons = []
    score   = 0

    fin = _keyword_hits(FINANCIAL_KW, lower)
    if fin:
        pts = min(len(fin) * 12, 35); score += pts
        top = ", ".join(f'"{k}"' for k in fin[:3])
        reasons.append(DetectionReason(label="Financial Keywords Detected",
            description=f"Found {len(fin)} financial term(s): {top}. Scammers use these to steal money or credentials.",
            scoreContribution=pts, iconCategory=IconCategory.financial))

    prize = _keyword_hits(PRIZE_KW, lower)
    if prize:
        pts = min(len(prize) * 14, 30); score += pts
        top = ", ".join(f'"{k}"' for k in prize[:3])
        reasons.append(DetectionReason(label="Prize / Lottery Language",
            description=f"Classic lottery-scam language: {top}. Legitimate organisations never announce prizes via SMS.",
            scoreContribution=pts, iconCategory=IconCategory.suspicious))

    urgency = _keyword_hits(URGENCY_KW, lower)
    if urgency:
        pts = min(len(urgency) * 10, 25); score += pts
        top = ", ".join(f'"{k}"' for k in urgency[:3])
        reasons.append(DetectionReason(label="Urgency & Pressure Tactics",
            description=f"{len(urgency)} urgency trigger(s): {top}. Creating artificial pressure is a core scam technique.",
            scoreContribution=pts, iconCategory=IconCategory.urgency))

    imp = _keyword_hits(IMPERSONATION_KW, lower)
    if imp:
        pts = min(len(imp) * 20, 35); score += pts
        top = ", ".join(f'"{k}"' for k in imp[:3])
        reasons.append(DetectionReason(label="Authority Impersonation",
            description=f"Claims to be from: {top}. Scammers impersonate government agencies and tech companies to create fear.",
            scoreContribution=pts, iconCategory=IconCategory.manipulation))

    inv = _keyword_hits(INVESTMENT_KW, lower)
    if inv:
        pts = min(len(inv) * 15, 30); score += pts
        top = ", ".join(f'"{k}"' for k in inv[:3])
        reasons.append(DetectionReason(label="Investment / Job Fraud",
            description=f"Investment scam language: {top}. Promises of easy money are a hallmark of fraud.",
            scoreContribution=pts, iconCategory=IconCategory.financial))

    short_m = SHORT_URL_RE.findall(text)
    url_m   = URL_RE.findall(text)
    if short_m:
        pts = 25; score += pts
        reasons.append(DetectionReason(label="Shortened / Obfuscated URL",
            description=f"Found {len(short_m)} shortened URL(s). Scammers hide malicious destinations behind link shorteners.",
            scoreContribution=pts, iconCategory=IconCategory.link))
    elif url_m:
        pts = 10; score += pts
        reasons.append(DetectionReason(label="Link Detected",
            description=f"Found {len(url_m)} link(s). Verify before clicking, especially if unexpected.",
            scoreContribution=pts, iconCategory=IconCategory.link))

    # Web addresses that copy a trusted name (micrisoft.com, paypa1-secure.com).
    for hit in lookalike.find_lookalikes(text)[:2]:
        label, why, pts = lookalike.describe(hit)
        score += pts
        reasons.append(DetectionReason(label=label, description=why,
            scoreContribution=pts, iconCategory=IconCategory.link))

    if _asks_for_otp(text):
        pts = 30; score += pts
        reasons.append(DetectionReason(label="OTP / Code Sharing Request",
            description="Asks you to share an OTP or code. No legitimate service ever asks you to share your OTP.",
            scoreContribution=pts, iconCategory=IconCategory.financial))
    elif OTP_RE.search(lower) and not (url_m or short_m):
        # A code being delivered, with no request and no link: the normal
        # shape of a genuine bank or app OTP. Scores nothing.
        pass
    elif OTP_RE.search(lower):
        pts = 15; score += pts
        reasons.append(DetectionReason(label="OTP Alongside a Link",
            description="An OTP arrives together with a link. Never enter a code on a page reached from a message.",
            scoreContribution=pts, iconCategory=IconCategory.financial))

    if DISCONNECTION_RE.search(text):
        pts = 30; score += pts
        reasons.append(DetectionReason(label="Service Disconnection Threat",
            description="Threatens to cut off your electricity, SIM or another service unless you act now. "
                        "Utilities don't disconnect over SMS; check with the provider's official number.",
            scoreContribution=pts, iconCategory=IconCategory.urgency))

    if DIGITAL_ARREST_RE.search(text):
        pts = 50; score += pts
        reasons.append(DetectionReason(label='"Digital arrest" threat',
            description="No police, CBI or court arrests anyone over a call or video call. "
                        "This is a well-known scam. Hang up and do not send money.",
            scoreContribution=pts, iconCategory=IconCategory.urgency))
    elif AUTHORITY_RE.search(text) and OFFICIAL_DEMAND_RE.search(text):
        pts = 40; score += pts
        reasons.append(DetectionReason(label='An "official" demanding money',
            description="It names an authority (police, CBI, customs, a court) and asks you to move money "
                        "or stay on a call. Real officials do not do this.",
            scoreContribution=pts, iconCategory=IconCategory.manipulation))

    if ADVANCE_FEE_RE.search(text):
        pts = 30; score += pts
        reasons.append(DetectionReason(label="Upfront Fee Demand",
            description="Asks for a fee before you can receive a prize, loan, parcel or job. "
                        "Real prizes and refunds never require paying first.",
            scoreContribution=pts, iconCategory=IconCategory.financial))


    has_link = bool(url_m or short_m)
    extra = [
        (_EARNINGS_RE.search(text) is not None, 35, 'Too-good-to-be-true earnings', 'Promises large daily or weekly pay for simple tasks, or asks for a deposit to start. This is the common "task / part-time job" scam.', IconCategory.financial, None),
        (_MISTAKE_RE.search(text) is not None, 45, '"Sent by mistake" request', 'Someone says they sent you money by mistake and asks for it back. Check your own bank statement first: the "credit" is often fake.', IconCategory.manipulation, None),
        (_APK_RE.search(text) is not None, 40, 'Asks you to install an app file', 'A link to an .apk file installs software from outside the Play Store. Banks and government offices never ask for this.', IconCategory.link, None),
        (_INSTALL_RE.search(text) is not None, 30, 'Asks you to install an app', 'Messages that push you to install an app to fix a bill, fine or account are a common way to plant spyware.', IconCategory.suspicious, 'link_or_reasons'),
        (_REMOTE_RE.search(text) is not None, 45, 'Remote-access app', 'Asks you to install a screen-sharing app. This lets a stranger see your screen and OTPs and move your money.', IconCategory.manipulation, None),
        (_REWARD_RE.search(text) is not None, 30, 'Reward to claim', 'Pushes you to claim a reward or gift through a link. Real rewards do not need a link from an unknown message.', IconCategory.suspicious, 'link'),
        (_INVEST_RE.search(text) is not None, 40, 'Investment that promises profit', 'Guaranteed or doubled returns do not exist. This is the pattern of crypto and stock-tip fraud.', IconCategory.financial, None),
        (_LOCK_RE.search(text) is not None, 25, 'Account "problem" with a link', 'Says your account or KYC has a problem and sends you to a link. Banks do not fix accounts through links in messages.', IconCategory.urgency, 'link'),
        (_REFUND_RE.search(text) is not None, 25, 'Refund with a link', 'A refund you did not ask for, to be claimed through a link or by entering bank details.', IconCategory.financial, 'link'),
        (_EMERGENCY_A_RE.search(text) is not None and _EMERGENCY_B_RE.search(text) is not None,
         40, 'Urgent money request from "family"', 'A relative or friend in trouble who needs money sent right now, on an unfamiliar number or UPI id. Call them on their usual number before sending anything.', IconCategory.manipulation, None),
    ]
    extra_hit_labels = []
    for hit, pts, label, desc, icon, needs in extra:
        if not hit:
            continue
        if needs == 'link' and not has_link:
            continue
        if needs == 'link_or_reasons' and not (has_link or reasons):
            continue
        score += pts
        extra_hit_labels.append(label)
        reasons.append(DetectionReason(label=label, description=desc,
            scoreContribution=pts, iconCategory=icon))

    # Multilingual rules (Hindi, Marathi, Hinglish and more English), shared with the phone.
    lex_rules, lex_concepts = lexicon_rules.fired_rules(text)
    seen = {r.label for r in reasons}
    lex_added = False
    for r in lex_rules:
        lex_added = True
        if r["label"] in seen:
            continue
        seen.add(r["label"])
        score += r["points"]
        reasons.append(DetectionReason(label=r["label"], description=r["desc"],
            scoreContribution=r["points"], iconCategory=getattr(IconCategory, r["icon"])))

    manip = _keyword_hits(MANIPULATION_KW, lower)
    if manip:
        pts = min(len(manip) * 8, 20); score += pts
        top = ", ".join(f'"{k}"' for k in manip[:3])
        reasons.append(DetectionReason(label="Psychological Manipulation",
            description=f"Manipulative language: {top}. Designed to bypass critical thinking.",
            scoreContribution=pts, iconCategory=IconCategory.manipulation))

    susp = _keyword_hits(SUSPICIOUS_KW, lower)
    if susp:
        pts = min(len(susp) * 5, 15); score += pts
        top = ", ".join(f'"{k}"' for k in susp[:3])
        reasons.append(DetectionReason(label="Suspicious Action Words",
            description=f"Action-driving language: {top}. Be cautious of messages asking you to click, download or install.",
            scoreContribution=pts, iconCategory=IconCategory.suspicious))

    phones = PHONE_RE.findall(text)
    if phones and reasons:
        score += 5
        reasons.append(DetectionReason(label="Embedded Phone Number",
            description=f"Found {len(phones)} phone number(s). Scammers embed numbers for direct voice contact with victims.",
            scoreContribution=5, iconCategory=IconCategory.suspicious))

    # A genuine OTP message: the code is delivered, the usual "do not share"
    # warning is present, nothing asks for it and there is no link. Words like
    # "transaction" and "Amazon" in it must not push it into "suspicious".
    if (_DELIVERED_OTP_RE.search(text) and _DO_NOT_SHARE_RE.search(text)
            and not _asks_for_otp(text) and not has_link):
        score = min(score, 20)

    if {r.label for r in reasons} == {"Financial Keywords Detected"}:
        # Bank words alone ("credit card", "PIN", "account") are not a scam signal.
        score = min(score, 25)
    if lex_added and "OTP_DELIVERED" not in lex_concepts:
        for bst in lexicon_rules.boosts_for(lex_concepts):
            if bst["label"] in seen:
                continue
            seen.add(bst["label"]); score += bst["points"]
            reasons.append(DetectionReason(label=bst["label"], description=bst["desc"],
                scoreContribution=bst["points"], iconCategory=IconCategory.urgency))
    lex_cap = lexicon_rules.cap_for(lex_concepts, has_link, lex_added or bool(extra_hit_labels))
    if lex_cap is not None:
        score = min(score, lex_cap)

    score = min(score, 100)

    if score >= 65:
        cls     = ScamClassification.scam
        summary = "High-confidence scam detected. Do NOT click any links, share any data, or call any numbers."
    elif score >= 30:
        cls     = ScamClassification.suspicious
        summary = "Multiple warning signals detected. Do NOT share personal or financial information. Verify independently."
    else:
        cls     = ScamClassification.safe
        summary = "No significant scam patterns detected. Always exercise normal caution."

    if not reasons:
        reasons.append(DetectionReason(label="No Threats Detected",
            description="No known scam patterns found in this message.",
            scoreContribution=0, iconCategory=IconCategory.safe))

    return AnalysisResult(classification=cls, riskScore=score, reasons=reasons,
                          summary=summary, aiPowered=False)

# ── OSINT — real API calls ─────────────────────────────────────────────────────
async def vt_lookup_hash(sha256: str) -> dict:
    if not VIRUSTOTAL_API_KEY:
        return {"malicious": 0, "suspicious": 0, "note": "VirusTotal not configured.", "checked": False}
    try:
        async with httpx.AsyncClient(timeout=10.0) as c:
            r = await c.get(
                f"https://www.virustotal.com/api/v3/files/{sha256}",
                headers={"x-apikey": VIRUSTOTAL_API_KEY},
            )
        if r.status_code == 200:
            stats = r.json().get("data", {}).get("attributes", {}).get("last_analysis_stats", {})
            mal, susp = stats.get("malicious", 0), stats.get("suspicious", 0)
            return {"malicious": mal, "suspicious": susp, "checked": True,
                    "note": f"{mal} vendor(s) flagged as malicious, {susp} suspicious." if (mal or susp) else "No detections on VirusTotal."}
        if r.status_code == 404:
            return {"malicious": 0, "suspicious": 0, "checked": True, "note": "Hash not found in VirusTotal (new or unknown file)."}
        # Any other status (bad key, quota, outage) is a failed lookup, not a
        # clean result: checked=False lets the app say "unavailable" rather
        # than present the file as having zero detections.
        logger.warning(f"VirusTotal lookup failed: HTTP {r.status_code}")
        return {"malicious": 0, "suspicious": 0, "checked": False,
                "note": f"VirusTotal lookup failed (HTTP {r.status_code})."}
    except Exception as e:
        logger.warning(f"VT lookup error: {e}")
        return {"malicious": 0, "suspicious": 0, "checked": False, "note": "VirusTotal lookup timed out."}

async def gsb_lookup_urls(urls: List[str]) -> List[dict]:
    if not GOOGLE_SAFE_BROWSING_KEY or not urls:
        return [{"url": u, "malicious": False, "note": "Safe Browsing not configured.", "checked": False} for u in urls]
    try:
        payload = {
            "client": {"clientId": "scamshield", "clientVersion": "3.0"},
            "threatInfo": {
                "threatTypes": ["MALWARE", "SOCIAL_ENGINEERING", "UNWANTED_SOFTWARE", "POTENTIALLY_HARMFUL_APPLICATION"],
                "platformTypes": ["ANY_PLATFORM"],
                "threatEntryTypes": ["URL"],
                "threatEntries": [{"url": u} for u in urls],
            },
        }
        async with httpx.AsyncClient(timeout=8.0) as c:
            r = await c.post(
                f"https://safebrowsing.googleapis.com/v4/threatMatches:find?key={GOOGLE_SAFE_BROWSING_KEY}",
                json=payload,
            )
        if r.status_code != 200:
            # A rejected key or an outage is not a verdict. Reporting these
            # URLs as "Clean per Google Safe Browsing" told users a phishing
            # link had been checked and found safe when it had not been
            # checked at all.
            reason = ""
            try:
                err = r.json().get("error", {})
                reason = err.get("status") or ""
                for d in err.get("details", []):
                    if d.get("reason"):
                        reason = d["reason"]
                        break
            except Exception:
                pass
            logger.warning(f"Safe Browsing lookup failed: HTTP {r.status_code} {reason}")
            suffix = f" {reason}" if reason else ""
            return [{"url": u, "malicious": False, "checked": False,
                     "note": f"Safe Browsing lookup failed (HTTP {r.status_code}{suffix})."} for u in urls]
        flagged = set()
        for m in (r.json().get("matches") or []):
            flagged.add(m.get("threat", {}).get("url", ""))
        return [{"url": u, "malicious": u in flagged, "checked": True,
                 "note": "Flagged by Google Safe Browsing." if u in flagged else "Clean per Google Safe Browsing."} for u in urls]
    except Exception as e:
        logger.warning(f"GSB lookup error: {e}")
        return [{"url": u, "malicious": False, "note": "Safe Browsing lookup failed.", "checked": False} for u in urls]

DOMAIN_RE = re.compile(r"^(?=.{1,253}$)(?!-)[A-Za-z0-9-]{1,63}(?<!-)(\.(?!-)[A-Za-z0-9-]{1,63}(?<!-))+$")

async def crtsh_domain_check(domain: str) -> dict:
    """Certificate Transparency lookup via crt.sh — free, no API key required.

    A domain with zero issued certificates, or whose earliest certificate is
    only days old, is a meaningful phishing/scam-infrastructure signal
    (legitimate sites typically have a longer TLS certificate history).
    """
    try:
        async with httpx.AsyncClient(timeout=8.0, follow_redirects=True) as c:
            r = await c.get(
                "https://crt.sh/",
                params={"q": domain, "output": "json"},
                headers={"User-Agent": "ScamShield/3.0 (+https://github.com/)"},
            )
        if r.status_code != 200 or not r.text.strip():
            return {"checked": False, "cert_count": 0, "first_seen_days_ago": None,
                    "note": "Certificate Transparency lookup unavailable."}
        try:
            entries = r.json()
        except ValueError:
            entries = []
        if not entries:
            return {"checked": True, "cert_count": 0, "first_seen_days_ago": None,
                    "note": "No TLS certificates found for this domain in Certificate Transparency logs — unusual for an established site."}
        dates = []
        for e in entries:
            raw = e.get("not_before")
            if not raw:
                continue
            try:
                dates.append(datetime.fromisoformat(raw.replace("Z", "+00:00")))
            except ValueError:
                continue
        first_seen_days = None
        if dates:
            earliest = min(dates)
            now = datetime.now(earliest.tzinfo) if earliest.tzinfo else datetime.now()
            first_seen_days = max(0, (now - earliest).days)
        return {
            "checked": True,
            "cert_count": len(entries),
            "first_seen_days_ago": first_seen_days,
            "note": (f"{len(entries)} certificate(s) on record"
                     + (f", oldest issued {first_seen_days} day(s) ago." if first_seen_days is not None else ".")),
        }
    except Exception as e:
        logger.warning(f"crt.sh lookup error: {e}")
        return {"checked": False, "cert_count": 0, "first_seen_days_ago": None,
                "note": "Certificate Transparency lookup failed."}

async def rdap_domain_age(domain: str) -> dict:
    """Domain-registration-age lookup via the public RDAP protocol (WHOIS's
    successor) — free, no API key required. rdap.org transparently routes
    the query to the correct registry's RDAP server.
    """
    try:
        async with httpx.AsyncClient(timeout=8.0, follow_redirects=True) as c:
            r = await c.get(f"https://rdap.org/domain/{domain}",
                             headers={"Accept": "application/rdap+json"})
        if r.status_code != 200:
            return {"checked": False, "registered_days_ago": None,
                    "note": "RDAP lookup unavailable for this domain/TLD."}
        data = r.json()
        registered_days_ago = None
        for event in data.get("events", []) or []:
            if event.get("eventAction") in ("registration", "last changed") and event.get("eventDate"):
                try:
                    when = datetime.fromisoformat(event["eventDate"].replace("Z", "+00:00"))
                    now = datetime.now(when.tzinfo) if when.tzinfo else datetime.now()
                    registered_days_ago = max(0, (now - when).days)
                    if event.get("eventAction") == "registration":
                        break
                except ValueError:
                    continue
        return {
            "checked": True,
            "registered_days_ago": registered_days_ago,
            "note": (f"Registered ~{registered_days_ago} day(s) ago." if registered_days_ago is not None
                     else "Registration date not available from RDAP."),
        }
    except Exception as e:
        logger.warning(f"RDAP lookup error: {e}")
        return {"checked": False, "registered_days_ago": None, "note": "RDAP lookup failed."}

async def domain_intel(domain: str) -> dict:
    """Combines the two free, keyless domain-trust signals above."""
    cert, rdap = await asyncio.gather(crtsh_domain_check(domain), rdap_domain_age(domain))
    is_new_domain = (
        (cert.get("first_seen_days_ago") is not None and cert["first_seen_days_ago"] < 30)
        or (rdap.get("registered_days_ago") is not None and rdap["registered_days_ago"] < 30)
        or (cert.get("checked") and cert.get("cert_count") == 0)
    )
    return {"domain": domain, "certificate_transparency": cert, "rdap": rdap, "newly_registered_or_unproven": is_new_domain}

async def abuseipdb_lookup(ip: str) -> dict:
    if not ABUSEIPDB_API_KEY:
        return {"abuseConfidenceScore": 0, "note": "AbuseIPDB not configured.", "checked": False}
    try:
        async with httpx.AsyncClient(timeout=8.0) as c:
            r = await c.get("https://api.abuseipdb.com/api/v2/check",
                            params={"ipAddress": ip, "maxAgeInDays": 90},
                            headers={"Accept": "application/json", "Key": ABUSEIPDB_API_KEY})
        if r.status_code == 200:
            sc = r.json().get("data", {}).get("abuseConfidenceScore", 0)
            return {"abuseConfidenceScore": sc, "checked": True,
                    "note": f"Abuse confidence: {sc}%." + (" ⚠ HIGH RISK IP." if sc > 50 else " Low risk.")}
        logger.warning(f"AbuseIPDB lookup failed: HTTP {r.status_code}")
        return {"abuseConfidenceScore": 0, "checked": False,
                "note": f"AbuseIPDB lookup failed (HTTP {r.status_code})."}
    except Exception as e:
        logger.warning(f"AbuseIPDB error: {e}")
        return {"abuseConfidenceScore": 0, "checked": False, "note": "AbuseIPDB lookup timed out."}

# ── APK static analysis pipeline ──────────────────────────────────────────────
SECRET_PATTERNS = {
    "aws_access_key":  re.compile(r"(A3T[A-Z0-9]|AKIA|AGPA|AIDA|AROA|AIPA|ANPA|ANVA|ASIA)[A-Z0-9]{16}"),
    "google_api_key":  re.compile(r"AIza[0-9A-Za-z\-_]{35}"),
    "firebase_url":    re.compile(r"https://[a-z0-9-]+\.firebaseio\.com"),
    "jwt_token":       re.compile(r"ey[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}"),
    "stripe_live_key": re.compile(r"sk_live_[0-9a-zA-Z]{24}"),
    "supabase_url":    re.compile(r"https://[a-z0-9-]+\.supabase\.co"),
    "openai_api_key":  re.compile(r"sk-[a-zA-Z0-9]{48}"),
    "github_token":    re.compile(r"(ghp|gho|ghu|ghs|ghr)_[a-zA-Z0-9]{36}"),
    "private_key":     re.compile(r"-----BEGIN (RSA|EC|DSA|OPENSSH) PRIVATE KEY-----"),
}

APK_URL_RE       = re.compile(r"https?://[^\s\"'<>]{4,200}")
PRINTABLE_STR_RE = re.compile(rb"[\x20-\x7e]{6,}")

# "says" is what the finding means for the person, shown in the app.
DANGEROUS_PERMS = {
    "sms":      {"suffixes": ["RECEIVE_SMS", "READ_SMS", "SEND_SMS"],    "score": 30,
                 "says": "Can read or send your SMS, including bank OTPs"},
    "overlay":  {"suffixes": ["SYSTEM_ALERT_WINDOW", "BIND_ACCESSIBILITY_SERVICE"], "score": 35,
                 "says": "Can draw over other apps or control your screen, as banking trojans do"},
    "install":  {"suffixes": ["INSTALL_PACKAGES", "REQUEST_INSTALL_PACKAGES"],      "score": 20,
                 "says": "Can install other apps"},
    "contacts": {"suffixes": ["READ_CONTACTS", "READ_CALL_LOG"],                    "score": 8,
                 "says": "Can read your contacts or call history"},
    "location": {"suffixes": ["ACCESS_FINE_LOCATION", "ACCESS_BACKGROUND_LOCATION"],"score": 10,
                 "says": "Can track your location"},
    "admin":    {"suffixes": ["BIND_DEVICE_ADMIN", "MANAGE_DEVICE_ADMINS"],         "score": 40,
                 "says": "Can make itself a device administrator, so it is hard to remove"},
}

_yara_rules    = None
_yara_attempted = False

def get_yara_rules():
    global _yara_rules, _yara_attempted
    if _yara_attempted:
        return _yara_rules
    _yara_attempted = True
    if not YARA_AVAILABLE:
        return None
    rules_path = BASE_DIR / "yara_rules" / "sample_rules.yar"
    if not rules_path.exists():
        rules_path = BASE_DIR.parent / "backend" / "yara_rules" / "sample_rules.yar"
    if not rules_path.exists():
        logger.warning(f"YARA rules not found: {rules_path}")
        return None
    try:
        _yara_rules = yara.compile(filepath=str(rules_path))
        logger.info("YARA rules compiled OK.")
    except Exception as e:
        logger.error(f"YARA compile error: {e}")
    return _yara_rules

def extract_strings(apk_path: str) -> bytes:
    chunks, total, LIMIT = [], 0, 20_000_000
    MAX_ENTRY_SIZE = 15_000_000
    MAX_TOTAL_UNCOMPRESSED = 100_000_000
    total_uncompressed = 0
    
    try:
        with zipfile.ZipFile(apk_path) as zf:
            infolist = zf.infolist()
            if len(infolist) > 10_000:
                logger.warning("Zip Bomb alert: Excessive ZIP entries count (>10,000)")
                return b"Warning: Excessive ZIP entry count"
                
            for info in infolist:
                if ".." in info.filename or info.filename.startswith("/"):
                    continue
                total_uncompressed += info.file_size
                if total_uncompressed > MAX_TOTAL_UNCOMPRESSED:
                    logger.warning("Zip Bomb alert: Total uncompressed size limit exceeded")
                    break
                    
                if info.file_size == 0 or info.file_size > MAX_ENTRY_SIZE:
                    continue
                ext = info.filename.rsplit(".", 1)[-1].lower() if "." in info.filename else ""
                if ext not in {"dex", "xml", "so", "json", "txt", "js", "html", "htm", "cfg", "properties"}:
                    continue
                try:
                    data = zf.read(info.filename)
                except Exception:
                    continue
                for m in PRINTABLE_STR_RE.finditer(data):
                    chunks.append(m.group()); total += len(m.group())
                    if total >= LIMIT:
                        break
                if total >= LIMIT:
                    break
    except zipfile.BadZipFile:
        pass
    return b"\n".join(chunks)

# LRU scan cache
_SCAN_CACHE: "OrderedDict[str, dict]" = OrderedDict()
_CACHE_MAX  = 128

def _cache_get(k: str):
    v = _SCAN_CACHE.get(k)
    if v:
        _SCAN_CACHE.move_to_end(k)
    return v

def _cache_put(k: str, v: dict):
    _SCAN_CACHE[k] = v
    _SCAN_CACHE.move_to_end(k)
    while len(_SCAN_CACHE) > _CACHE_MAX:
        _SCAN_CACHE.popitem(last=False)

ANDROID_NS_PERMISSION = "{http://schemas.android.com/apk/res/android}permission"

# Hosts whose URLs are XML namespaces or library documentation links. They are
# in nearly every APK and say nothing about where the app connects. Kept in
# step with ignoreDomains in lib/services/apk_analyzer_service.dart.
BOILERPLATE_URL_HOSTS = {
    "schemas.android.com", "www.w3.org", "w3.org", "ns.adobe.com", "xmlpull.org",
    "www.xmlpull.org", "schemas.xmlsoap.org", "purl.org", "java.sun.com",
    "developer.android.com", "kotlinlang.org", "apache.org", "www.apache.org",
    "youtrack.jetbrains.com", "flutter.dev",
}


def _is_boilerplate_url(url: str) -> bool:
    try:
        return (urlparse(url).hostname or "").lower() in BOILERPLATE_URL_HOSTS
    except ValueError:
        return False


def _component_permissions(apk) -> List[str]:
    """android:permission values on the manifest's elements, such as
    BIND_ACCESSIBILITY_SERVICE on a service or BIND_DEVICE_ADMIN on a receiver."""
    try:
        manifest = apk.get_android_manifest_xml()
        if manifest is None:
            return []
        return sorted({
            el.get(ANDROID_NS_PERMISSION)
            for el in manifest.iter()
            if isinstance(el.tag, str) and el.get(ANDROID_NS_PERMISSION)
        })
    except Exception:
        return []


def _safe_browsing_section(results: List[dict]) -> dict:
    """The report's Safe Browsing part. "checked" only when Google answered
    for every address: a key that Google refuses must not read as "all the
    app's web addresses are clean"."""
    checked = bool(results) and all(r.get("checked") for r in results)
    section: dict = {"results": results, "checked": checked}
    if results and not checked:
        if not GOOGLE_SAFE_BROWSING_KEY:
            section["note"] = ("Safe Browsing is not set up on the server, so the "
                               "app's web addresses were not checked.")
        else:
            why = next((r.get("note") for r in results if r.get("note")), "")
            section["note"] = ("Google Safe Browsing could not check the app's web "
                               f"addresses. {why}").strip()
    return section


NOT_AN_APP = "This file is not an Android app. It may be damaged or only renamed to .apk."


def _is_android_package(contents: bytes) -> bool:
    """A ZIP that holds an AndroidManifest.xml. Any other ZIP renamed to .apk
    is not an app, and scoring it would report a made-up risk."""
    try:
        with zipfile.ZipFile(io.BytesIO(contents)) as z:
            return "AndroidManifest.xml" in z.namelist()
    except (zipfile.BadZipFile, ValueError):
        return False


# Longest the optional online lookups may take, all together, before a scan
# answers without them.
ONLINE_CHECK_BUDGET = float(os.getenv("ONLINE_CHECK_BUDGET", "8"))

async def analyze_apk_file(apk_path: str, file_size: int) -> dict:
    with open(apk_path, "rb") as f:
        raw = f.read()
    md5    = hashlib.md5(raw).hexdigest()
    sha1   = hashlib.sha1(raw).hexdigest()
    sha256 = hashlib.sha256(raw).hexdigest()

    cached = _cache_get(sha256)
    if cached:
        logger.info(f"Cache hit: {sha256[:12]}")
        return {**cached, "cached": True}

    risk_factors: List[str] = []
    risk_breakdown: List[dict] = []  # structured score contributions for UI display
    score = 15  # baseline
    dangerous_permissions: List[str] = []

    # 1. Androguard manifest / permission / cert analysis
    permissions, package_name, certificates = [], "unknown", []
    component_permissions: List[str] = []
    is_signed, androguard_status = False, "unavailable"
    if ANDROGUARD_AVAILABLE:
        try:
            # CPU-heavy parsing runs in a worker thread: on the event loop it
            # froze the whole server (even /health) for the length of a scan,
            # and a host can restart a service that stops answering.
            apk          = await asyncio.to_thread(AndroguardAPK, apk_path)
            permissions  = apk.get_permissions() or []
            component_permissions = _component_permissions(apk)
            package_name = apk.get_package() or "unknown"
            is_signed    = apk.is_signed()
            if is_signed:
                for cert in apk.get_certificates():
                    certificates.append({
                        "issuer":  cert.issuer.human_friendly,
                        "subject": cert.subject.human_friendly,
                        "sha1":    cert.sha1.hex(),
                        "sha256":  cert.sha256.hex(),
                    })
            androguard_status = "success"
        except Exception as e:
            androguard_status = f"error: {str(e)[:80]}"
            logger.warning(f"Androguard failed: {e}")

    # An accessibility service or device-admin receiver is declared on the
    # app's own components, not requested with <uses-permission>, so
    # get_permissions() alone never shows the two strongest banking-trojan
    # signs.
    perm_str = " ".join(permissions + component_permissions).upper()
    for group, cfg in DANGEROUS_PERMS.items():
        matched = [s for s in cfg["suffixes"] if s in perm_str]
        if matched:
            pts = cfg["score"]; score += pts
            label = f"{cfg['says']} ({', '.join(matched)})"
            risk_factors.append(f"{cfg['says']} ({', '.join(matched)}).")
            risk_breakdown.append({"factor": label, "points": pts, "category": "permissions"})
            dangerous_permissions.extend(matched)

    if androguard_status == "success" and not is_signed:
        risk_factors.append("The app is not signed by its maker, which genuine apps always are.")
        score += 20
        risk_breakdown.append({"factor": "Not signed by its maker", "points": 20, "category": "manifest"})

    # 2. String extraction
    blob = await asyncio.to_thread(extract_strings, apk_path)
    text = blob.decode("latin-1", errors="ignore")

    # 3. Secret detection
    secrets_found: dict = {}
    for name, pat in SECRET_PATTERNS.items():
        n = len(pat.findall(text))
        if n:
            secrets_found[name] = n
    if secrets_found:
        pts = 25
        risk_factors.append(f"Hardcoded secrets in DEX/resources: {', '.join(secrets_found.keys())}."); score += pts
        risk_breakdown.append({"factor": f"Hardcoded secrets ({', '.join(secrets_found.keys())})", "points": pts, "category": "secrets"})

    # 4. URL extraction + suspicious URL check
    urls = sorted(u for u in set(APK_URL_RE.findall(text)) if not _is_boilerplate_url(u))[:50]
    suspicious_indicators = ["bit.ly", "tinyurl", "ngrok", "free", "prize", "earn", "money"]
    suspicious_urls = [u for u in urls if any(s in u.lower() for s in suspicious_indicators)]
    if urls:
        pts = 10 + (10 if suspicious_urls else 0); score += pts
        risk_factors.append(f"Contains {len(urls)} web address(es) it may connect to" +
                            (f", {len(suspicious_urls)} of them suspicious." if suspicious_urls else "."))
        risk_breakdown.append({"factor": f"Web addresses inside the app ({len(urls)}{', '+str(len(suspicious_urls))+' suspicious' if suspicious_urls else ''})", "points": pts, "category": "network"})

    # 5. YARA signatures
    yara_matches: List[str] = []
    rules = get_yara_rules()
    if rules:
        try:
            matches = await asyncio.to_thread(rules.match, data=blob, timeout=20)
            yara_matches = [m.rule for m in matches]
        except Exception as e:
            logger.warning(f"YARA error: {e}")
    if yara_matches:
        pts = 40
        risk_factors.append(f"YARA malware signatures: {', '.join(yara_matches)}."); score += pts
        risk_breakdown.append({"factor": f"YARA signatures matched: {', '.join(yara_matches)}", "points": pts, "category": "yara"})

    # 6-8. Online lookups (VirusTotal, Safe Browsing, domain history) are
    # independent, so they run together under one shared time budget instead of
    # one after another. A slow or unreachable service used to add up to ~30 s
    # to every scan; now it costs at most ONLINE_CHECK_BUDGET seconds and is
    # reported as "not checked" rather than holding the answer back.
    hostnames: List[str] = []
    seen_hosts = set()
    for u in urls[:10]:
        try:
            host = urlparse(u if "://" in u else f"http://{u}").hostname
        except ValueError:
            host = None
        if host and host not in seen_hosts and DOMAIN_RE.fullmatch(host):
            seen_hosts.add(host)
            hostnames.append(host)
        if len(hostnames) >= 3:
            break

    async def _budgeted(coro, fallback):
        try:
            return await asyncio.wait_for(coro, timeout=ONLINE_CHECK_BUDGET)
        except Exception as e:
            logger.warning(f"Online check skipped: {type(e).__name__}")
            return fallback

    vt_fallback = {"malicious": 0, "suspicious": 0, "checked": False, "note": "VirusTotal did not answer in time."}
    gsb_fallback = [{"url": u, "malicious": False, "note": "Safe Browsing did not answer in time.", "checked": False} for u in urls[:10]]
    vt_result, gsb_results, domain_intel_results = await asyncio.gather(
        _budgeted(vt_lookup_hash(sha256), vt_fallback),
        _budgeted(gsb_lookup_urls(urls[:10]), gsb_fallback) if urls else asyncio.sleep(0, result=[]),
        _budgeted(asyncio.gather(*(domain_intel(h) for h in hostnames)), []) if hostnames else asyncio.sleep(0, result=[]),
    )
    domain_intel_results = list(domain_intel_results)

    if vt_result.get("malicious", 0) > 0:
        pts = min(vt_result["malicious"] * 5, 40)
        risk_factors.append(f"VirusTotal: {vt_result['malicious']} vendor(s) flagged as malicious.")
        score += pts
        risk_breakdown.append({"factor": f"VirusTotal: {vt_result['malicious']} malicious detections", "points": pts, "category": "virustotal"})

    gsb_flagged = [r for r in gsb_results if r.get("malicious")]
    if gsb_flagged:
        pts = min(len(gsb_flagged) * 15, 40)
        risk_factors.append(f"Google Safe Browsing: {len(gsb_flagged)} embedded URL(s) flagged as dangerous.")
        score += pts
        risk_breakdown.append({"factor": f"Safe Browsing: {len(gsb_flagged)} dangerous URL(s)", "points": pts, "category": "safe_browsing"})

    unproven = [d for d in domain_intel_results if d.get("newly_registered_or_unproven")]
    if unproven:
        pts = min(len(unproven) * 10, 20)
        names = ", ".join(d["domain"] for d in unproven)
        risk_factors.append(f"Newly-registered or certificate-history-free domain(s): {names}.")
        score += pts
        risk_breakdown.append({"factor": f"Unproven domain(s): {names}", "points": pts, "category": "domain_intel"})

    score = max(0, min(100, score))
    level = ("CRITICAL" if score >= 75 else "HIGH" if score >= 50 else "MEDIUM" if score >= 30 else "LOW")

    if not risk_factors:
        risk_factors.append("No major threat patterns found in static analysis.")

    # The starting score is listed too, so the lines add up to the total the
    # app shows under them (unless the total was capped at 100).
    risk_breakdown.insert(0, {
        "factor": "Starting score for any app installed from outside the Play Store"
        if len(risk_breakdown) else "Starting score (no threats detected)",
        "points": 15, "category": "baseline",
    })

    report = {
        "scan_mode": "server",
        "risk": {
            "level": level,
            "score": score,
            "details": risk_factors,
            "breakdown": risk_breakdown,
        },
        "ai_explanation": (
            f"Full-stack analysis completed: Androguard manifest parsing "
            f"({'OK' if androguard_status == 'success' else 'unavailable'}), "
            f"DEX/resource string extraction ({len(secrets_found)} secret type(s) found), "
            f"YARA signature matching ({len(yara_matches)} hit(s)), "
            f"VirusTotal hash check ({'configured' if VIRUSTOTAL_API_KEY else 'not configured'}), "
            f"Google Safe Browsing URL check ({'configured' if GOOGLE_SAFE_BROWSING_KEY else 'not configured'}). "
            f"Risk level: {level} ({score}/100)."
        ),
        "file_info": {"md5": md5, "sha1": sha1, "sha256": sha256, "size": file_size},
        "androguard": {
            "status": androguard_status,
            # Requested permissions, then those declared on components (an
            # accessibility service, a device-admin receiver), so the app's
            # list shows every permission it highlights.
            "permissions": permissions + [c for c in component_permissions if c not in permissions],
            "component_permissions": component_permissions,
            "dangerous_permissions": dangerous_permissions,
            "package_name": package_name,
            "certificates": certificates,
        },
        "secrets": {"findings": secrets_found, "urls": urls, "suspicious_urls": suspicious_urls},
        "yara": {"matches": yara_matches},
        "osint": {
            "virustotal":    {**vt_result},
            "safe_browsing": _safe_browsing_section(gsb_results),
            "domain_intel":  {"results": domain_intel_results, "checked": True},
        },
    }
    _cache_put(sha256, report)
    return {**report, "cached": False}

# ── API Routes ─────────────────────────────────────────────────────────────────
@app.get("/")
async def root():
    return {
        "status": "ok", "service": "ScamShield API", "version": "3.0.0",
        "gemini_available":    AI_AVAILABLE,
        "virustotal":          bool(VIRUSTOTAL_API_KEY),
        "safe_browsing":       bool(GOOGLE_SAFE_BROWSING_KEY),
        "abuseipdb":           bool(ABUSEIPDB_API_KEY),
        "domain_intel":        True,  # crt.sh + RDAP — always available, no API key
        "androguard":          ANDROGUARD_AVAILABLE,
        "yara":                YARA_AVAILABLE,
        # Which AI providers have a key; /selftest says whether each works.
        **{f"ai_{p.name}": p.configured for p in AI_PROVIDERS},
    }

@app.get("/selftest")
@limiter.limit("6/minute")
async def selftest(request: Request):
    """Live check of each third-party integration with a harmless known probe.

    GET / only says whether a key is set; this says whether the key actually
    works (a key can be present but rejected, over quota, or not enabled for
    the API). Returns {name: {"ok": bool, "detail": str}}. No key values are
    ever returned.
    """
    eicar_sha256 = "275a021bbfb6489e54d471899f7db9d1663fc695ec2fe2a2c4538aabf651fd0f"
    vt, gsb, abuse, ai = await asyncio.gather(
        vt_lookup_hash(eicar_sha256),
        gsb_lookup_urls(["http://testsafebrowsing.appspot.com/s/malware.html"]),
        abuseipdb_lookup("8.8.8.8"),
        AI_CHAIN.probe(),
    )
    g = gsb[0] if gsb else {"checked": False, "note": "no result"}
    return {
        "virustotal": {"ok": bool(vt.get("checked")), "detail": vt.get("note", "")},
        "safe_browsing": {"ok": bool(g.get("checked")), "detail": g.get("note", "")},
        "abuseipdb": {"ok": bool(abuse.get("checked")), "detail": abuse.get("note", "")},
        "androguard": {"ok": ANDROGUARD_AVAILABLE,
                       "detail": "Installed." if ANDROGUARD_AVAILABLE else "androguard is not installed on the server."},
        "yara": {"ok": YARA_AVAILABLE,
                 "detail": "Installed." if YARA_AVAILABLE else "yara-python is not installed on the server."},
        # Kept under its old name for apps that already read it: true when
        # any AI provider answered.
        "gemini_available": {
            "ok": any(v["ok"] for v in ai.values()),
            "detail": ", ".join(f"{k[3:]}: {'ok' if v['ok'] else 'no'}" for k, v in ai.items())
                      + f". Mode: {ai_providers.ai_mode()}.",
        },
        **ai,
    }

@app.get("/health")
async def health():
    return {"status": "healthy"}

@app.post("/analyze", response_model=AnalysisResult)
@limiter.limit("60/minute")
async def analyze_message(request: Request, body: AnalysisRequest):
    text = body.text.strip()
    if not text:
        return AnalysisResult(
            classification=ScamClassification.safe, riskScore=0,
            reasons=[DetectionReason(label="No Content", description="No message provided.",
                                     scoreContribution=0, iconCategory=IconCategory.safe)],
            summary="No content provided.", aiPowered=False)
    res = await analyze_text(text)
    log_audit_event("text", text[:100], res.riskScore, res.classification.value)
    return res

MAX_IMAGE_SIZE = 10 * 1024 * 1024
MAX_AUDIO_SIZE = 25 * 1024 * 1024  # Groq's Whisper upload limit

def _sniff_audio_extension(contents: bytes, filename: str) -> str:
    """Whisper picks its decoder from the file extension, and phone recorders
    often hand over odd or missing ones, so trust the bytes first."""
    head = contents[:16]
    if head[:4] == b"RIFF":
        return ".wav"
    if head[:3] == b"ID3" or head[:2] in (b"\xff\xfb", b"\xff\xf3", b"\xff\xf2"):
        return ".mp3"
    if head[4:8] == b"ftyp":
        return ".m4a"
    if head[:4] == b"OggS":
        return ".ogg"
    if head[:4] == b"fLaC":
        return ".flac"
    if head[:4] == b"\x1a\x45\xdf\xa3":
        return ".webm"
    ext = os.path.splitext(filename or "")[1].lower()
    return ext if ext in (".wav", ".mp3", ".m4a", ".ogg", ".opus", ".flac", ".webm", ".mp4") else ".m4a"

_AUDIO_MIME = {
    ".wav": "audio/wav", ".mp3": "audio/mp3", ".m4a": "audio/mp4", ".mp4": "audio/mp4",
    ".ogg": "audio/ogg", ".opus": "audio/ogg", ".flac": "audio/flac", ".webm": "audio/webm",
}

async def transcribe_audio(contents: bytes, filename: str) -> Optional[str]:
    """Speech-to-text for a voice note. Returns None when no transcription
    provider is configured or every attempt failed, so the caller can say so
    instead of scoring a recording it never heard."""
    ext = _sniff_audio_extension(contents, filename)
    if GROQ_AVAILABLE:
        for model in ("whisper-large-v3-turbo", "whisper-large-v3"):
            try:
                async with httpx.AsyncClient(timeout=60.0) as client:
                    resp = await client.post(
                        "https://api.groq.com/openai/v1/audio/transcriptions",
                        headers={"Authorization": f"Bearer {_groq_key}"},
                        files={"file": (f"voice{ext}", contents, _AUDIO_MIME.get(ext, "audio/mp4"))},
                        data={"model": model, "response_format": "json", "temperature": "0"},
                    )
                resp.raise_for_status()
                return str(resp.json().get("text", "")).strip()
            except Exception as e:
                logger.warning(f"Groq {model} transcription failed: {str(e)[:120]}")
    if gemini_client:
        for model in GEMINI_MODELS:
            try:
                resp = await asyncio.to_thread(
                    gemini_client.models.generate_content,
                    model=model,
                    contents=[
                        genai_types.Part.from_bytes(data=contents, mime_type=_AUDIO_MIME.get(ext, "audio/mp4")),
                        "Transcribe the speech in this audio verbatim. Return only the transcript. "
                        "If there is no speech, return an empty string.",
                    ],
                )
                return (resp.text or "").strip()
            except Exception as e:
                logger.warning(f"Gemini {model} transcription failed: {str(e)[:120]}")
    return None

@app.post("/analyze-voice", response_model=AnalysisResult)
@limiter.limit("20/minute")
async def analyze_voice(request: Request, file: UploadFile = File(...)):
    contents = await file.read(MAX_AUDIO_SIZE + 1)
    if not contents:
        raise HTTPException(400, "Audio file is empty.")
    if len(contents) > MAX_AUDIO_SIZE:
        raise HTTPException(413, f"Audio exceeds the {MAX_AUDIO_SIZE // (1024 * 1024)} MB limit.")

    transcript = await transcribe_audio(contents, file.filename or "")
    if transcript is None:
        raise HTTPException(503, "Voice transcription is not available on this server right now.")
    if len(transcript) < 3:
        raise HTTPException(422, "No speech was detected in this recording.")

    text = transcript[:MAX_TEXT_LENGTH]
    result = await analyze_text(text)
    log_audit_event("voice", file.filename or "voice_note.wav", result.riskScore, result.classification.value)
    return result

_ocr_languages: Optional[str] = None
OCR_MAX_SIDE = 1600  # phone screenshots are ~2400 px tall; text stays legible at this size


class OCRTimeout(RuntimeError):
    """Tesseract was installed but did not finish in time (slow shared CPU)."""


def _ocr_image_bytes(contents: bytes) -> str:
    """Reads the text in a screenshot with Tesseract. Blocking, so callers run
    it in a worker thread. Raises ValueError for a file that is not an image
    and RuntimeError when OCR itself is not installed."""
    global _ocr_languages
    try:
        import PIL.Image
        import pytesseract
    except ImportError:
        raise RuntimeError("Pillow/pytesseract not installed")
    try:
        image = PIL.Image.open(io.BytesIO(contents))
        image.load()
    except Exception:
        raise ValueError("not a readable image")
    # A full-size phone screenshot can take tens of seconds on a small shared
    # CPU and was timing out; at 1600 px / greyscale it reads the same text in
    # a fraction of the time.
    try:
        if max(image.size) > OCR_MAX_SIDE:
            image.thumbnail((OCR_MAX_SIDE, OCR_MAX_SIDE))
        image = image.convert("L")
    except Exception:
        raise ValueError("not a readable image")
    try:
        if _ocr_languages is None:
            available = set(pytesseract.get_languages(config=""))
            wanted = [l for l in ("eng", "hin") if l in available]
            _ocr_languages = "+".join(wanted) or "eng"
        return pytesseract.image_to_string(image, lang=_ocr_languages, timeout=40)
    except (pytesseract.TesseractNotFoundError, RuntimeError) as e:
        if "timeout" in str(e).lower():
            raise OCRTimeout(str(e))
        raise RuntimeError(str(e))

@app.post("/analyze-image", response_model=AnalysisResult)
@limiter.limit("20/minute")
async def analyze_image(request: Request, file: UploadFile = File(...)):
    contents = await file.read(MAX_IMAGE_SIZE + 1)
    if not contents:
        raise HTTPException(400, "Image file is empty.")
    if len(contents) > MAX_IMAGE_SIZE:
        raise HTTPException(413, f"Image exceeds the {MAX_IMAGE_SIZE // (1024 * 1024)} MB limit.")

    try:
        extracted = await asyncio.to_thread(_ocr_image_bytes, contents)
    except ValueError:
        raise HTTPException(400, "This file is not a readable image.")
    except OCRTimeout as e:
        logger.warning(f"OCR timed out: {str(e)[:160]}")
        raise HTTPException(503, "Reading this picture took too long. Try again in a minute, or crop the screenshot to just the message.")
    except RuntimeError as e:
        logger.warning(f"OCR unavailable: {str(e)[:160]}")
        raise HTTPException(503, "Text recognition is not available on this server right now.")

    text = " ".join(extracted.split())[:MAX_TEXT_LENGTH]
    if len(text) < 3:
        raise HTTPException(422, "No readable text was found in this image.")

    result = await analyze_text(text)
    log_audit_event("image", file.filename or "screenshot.png", result.riskScore, result.classification.value)
    return result

@app.post("/scan", response_model=ScanResult)
@limiter.limit("10/minute")
async def scan_apk(request: Request, file: UploadFile = File(...)):
    if not (file.filename or "").lower().endswith(".apk"):
        raise HTTPException(400, "Only Android apps (.apk files) can be scanned here.")
    contents = await file.read(MAX_APK_SIZE + 1)
    if not contents:
        raise HTTPException(400, "This file is empty.")
    if len(contents) > MAX_APK_SIZE:
        raise HTTPException(413, f"This file is larger than the {MAX_APK_SIZE // (1024*1024)} MB limit.")
    if not zipfile.is_zipfile(io.BytesIO(contents)):
        raise HTTPException(400, NOT_AN_APP)
    if not _is_android_package(contents):
        raise HTTPException(400, NOT_AN_APP)
    tmp = tempfile.NamedTemporaryFile(delete=False, suffix=".apk")
    try:
        tmp.write(contents)
        tmp.close()
        report = await analyze_apk_file(tmp.name, len(contents))
        log_audit_event("apk", file.filename or "uploaded.apk", report["risk"]["score"], report["risk"]["level"])
        return report
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"/scan error: {e}")
        raise HTTPException(500, "Internal error analysing APK.")
    finally:
        try:
            os.unlink(tmp.name)
        except OSError:
            pass

@app.get("/osint/hash/{file_hash}")
@limiter.limit("60/minute")
async def osint_hash(request: Request, file_hash: str):
    if not re.fullmatch(r"[A-Fa-f0-9]{32}|[A-Fa-f0-9]{40}|[A-Fa-f0-9]{64}", file_hash):
        raise HTTPException(400, "Invalid hash format (MD5/SHA-1/SHA-256 expected).")
    return await vt_lookup_hash(file_hash.lower())

async def vt_lookup_url(url: str) -> dict:
    """VirusTotal reputation for a URL (read-only lookup, nothing is submitted)."""
    if not VIRUSTOTAL_API_KEY:
        return {"url": url, "malicious": 0, "suspicious": 0, "checked": False,
                "note": "VirusTotal not configured."}
    url_id = base64.urlsafe_b64encode(url.encode()).decode().rstrip("=")
    try:
        async with httpx.AsyncClient(timeout=10.0) as c:
            r = await c.get(f"https://www.virustotal.com/api/v3/urls/{url_id}",
                            headers={"x-apikey": VIRUSTOTAL_API_KEY})
        if r.status_code == 200:
            stats = r.json().get("data", {}).get("attributes", {}).get("last_analysis_stats", {})
            mal, susp = stats.get("malicious", 0), stats.get("suspicious", 0)
            return {"url": url, "malicious": mal, "suspicious": susp, "checked": True,
                    "note": f"{mal} vendor(s) flagged as malicious, {susp} suspicious." if (mal or susp)
                    else "No detections on VirusTotal."}
        if r.status_code == 404:
            return {"url": url, "malicious": 0, "suspicious": 0, "checked": True,
                    "note": "Not seen by VirusTotal before."}
        logger.warning(f"VirusTotal URL lookup failed: HTTP {r.status_code}")
        return {"url": url, "malicious": 0, "suspicious": 0, "checked": False,
                "note": f"VirusTotal lookup failed (HTTP {r.status_code})."}
    except Exception as e:
        logger.warning(f"VT URL lookup error: {e}")
        return {"url": url, "malicious": 0, "suspicious": 0, "checked": False,
                "note": "VirusTotal lookup timed out."}

@app.post("/osint/urls")
@limiter.limit("60/minute")
async def osint_urls(request: Request, body: UrlCheckRequest):
    # VirusTotal's free tier is 4 lookups a minute, so only the first few URLs.
    vt = await asyncio.gather(*(vt_lookup_url(u) for u in body.urls[:3]))
    return {"results": await gsb_lookup_urls(body.urls), "virustotal": list(vt)}

@app.get("/osint/ip/{ip}")
@limiter.limit("60/minute")
async def osint_ip(request: Request, ip: str):
    try:
        ipaddress.ip_address(ip)
    except ValueError:
        raise HTTPException(400, "Invalid IP address.")
    return await abuseipdb_lookup(ip)

@app.get("/osint/domain/{domain}")
@limiter.limit("60/minute")
async def osint_domain(request: Request, domain: str):
    """Domain-trust check using two free, keyless sources: Certificate
    Transparency logs (crt.sh) and RDAP registration data (rdap.org).
    Unlike the other /osint/* routes, this never returns a "not configured"
    placeholder — both sources are always available without an API key."""
    domain = domain.strip().lower()
    if not DOMAIN_RE.fullmatch(domain):
        raise HTTPException(400, "Invalid domain format.")
    try:
        ipaddress.ip_address(domain)
        raise HTTPException(400, "Expected a domain name, not an IP address — use /osint/ip/{ip} instead.")
    except ValueError:
        pass
    return await domain_intel(domain)

@app.post("/report", response_model=ScamReportResponse)
@limiter.limit("5/minute")
async def report_scam_indicator(request: Request, body: ScamReportRequest):
    """Lets a user flag a phone number/URL/domain as a scam. Anti-abuse note:
    this only records the report — see REPORT_THRESHOLD_FOR_SIGNAL and
    GET /reputation for how (and when) reports actually surface as a signal,
    so a handful of malicious reports can't tank a legitimate number/site."""
    normalized = _normalize_indicator(body.indicator_type.value, body.indicator_value)
    if not normalized:
        raise HTTPException(400, "indicator_value is empty after normalization.")

    try:
        conn = sqlite3.connect(str(DB_PATH))
        cur = conn.cursor()
        cur.execute(
            "SELECT report_count, category FROM scam_reports WHERE indicator_type = ? AND indicator_value = ?",
            (body.indicator_type.value, normalized),
        )
        row = cur.fetchone()
        if row:
            new_count = row[0] + 1
            category = body.category or row[1]
            cur.execute(
                """UPDATE scam_reports SET report_count = ?, category = ?, last_reported = CURRENT_TIMESTAMP
                   WHERE indicator_type = ? AND indicator_value = ?""",
                (new_count, category, body.indicator_type.value, normalized),
            )
        else:
            new_count = 1
            category = body.category
            cur.execute(
                """INSERT INTO scam_reports (indicator_type, indicator_value, category, report_count)
                   VALUES (?, ?, ?, 1)""",
                (body.indicator_type.value, normalized, category),
            )
        conn.commit()
        conn.close()
    except Exception as e:
        logger.warning(f"Scam report write error: {e}")
        raise HTTPException(500, "Failed to record report.")

    return ScamReportResponse(
        indicator_type=body.indicator_type.value,
        indicator_value=normalized,
        report_count=new_count,
        category=category,
    )

@app.get("/reputation/{indicator_type}/{indicator_value:path}", response_model=ReputationResponse)
@limiter.limit("60/minute")
async def get_indicator_reputation(request: Request, indicator_type: ScamReportType, indicator_value: str):
    """Checks whether a number/URL/domain has been community-reported as a
    scam. `reported` only turns true once REPORT_THRESHOLD_FOR_SIGNAL
    independent reports exist — report_count is still returned below that
    so callers can see raw counts if they want them."""
    normalized = _normalize_indicator(indicator_type.value, indicator_value)
    try:
        conn = sqlite3.connect(str(DB_PATH))
        cur = conn.cursor()
        cur.execute(
            """SELECT report_count, category, first_reported, last_reported FROM scam_reports
               WHERE indicator_type = ? AND indicator_value = ?""",
            (indicator_type.value, normalized),
        )
        row = cur.fetchone()
        conn.close()
    except Exception as e:
        logger.warning(f"Reputation lookup error: {e}")
        raise HTTPException(503, "Reputation lookup temporarily unavailable.")

    ext = None
    if indicator_type.value == "phone" and normalized.isdigit() and len(normalized) == 10:
        ext = await phone_lookup.lookup(normalized)
    ext_fields = (
        dict(external_provider=ext["provider"], external_score=ext["score"],
             external_flags=ext["flags"], external_flagged=ext["flagged"])
        if ext else {}
    )

    if not row:
        return ReputationResponse(
            indicator_type=indicator_type.value,
            indicator_value=normalized,
            reported=False,
            report_count=0,
            **ext_fields,
        )

    return ReputationResponse(
        indicator_type=indicator_type.value,
        indicator_value=normalized,
        reported=row[0] >= REPORT_THRESHOLD_FOR_SIGNAL,
        report_count=row[0],
        category=row[1],
        first_reported=row[2],
        last_reported=row[3],
        **ext_fields,
    )

@app.post("/feedback/verdict", response_model=VerdictFeedbackResponse)
@limiter.limit("20/minute")
async def submit_verdict_feedback(request: Request, body: VerdictFeedbackRequest):
    """Records whether a verdict the app produced was actually right.

    This closes the loop that a pure heuristic/LLM pipeline otherwise never
    gets: a false positive on a legitimate bank SMS is invisible to us unless
    the person who received it says so. Anonymous by construction — no account
    is required and no message content is accepted, only its hash.

    Re-voting the same way on the same message is idempotent (the UNIQUE
    constraint absorbs it); changing your mind replaces the earlier vote, so a
    single user can never stack multiple counts onto one message.
    """
    try:
        conn = sqlite3.connect(str(DB_PATH))
        cur = conn.cursor()
        # A person may only hold one opinion per message. Clearing the other
        # agreements first means switching from "missed" to "correct" moves the
        # vote rather than counting twice.
        cur.execute(
            "DELETE FROM verdict_feedback WHERE content_hash = ? AND agreement != ?",
            (body.content_hash, body.agreement.value),
        )
        cur.execute(
            """INSERT INTO verdict_feedback (content_hash, classification, risk_score, agreement, note)
               VALUES (?, ?, ?, ?, ?)
               ON CONFLICT(content_hash, agreement) DO UPDATE SET
                   classification = excluded.classification,
                   risk_score     = excluded.risk_score,
                   note           = excluded.note,
                   created_at     = CURRENT_TIMESTAMP""",
            (
                body.content_hash,
                body.classification.value,
                body.risk_score,
                body.agreement.value,
                body.note,
            ),
        )
        cur.execute("SELECT COUNT(*) FROM verdict_feedback")
        total = cur.fetchone()[0]
        conn.commit()
        conn.close()
    except Exception as e:
        logger.warning(f"Verdict feedback write error: {e}")
        raise HTTPException(500, "Failed to record feedback.")

    log_audit_event("verdict_feedback", body.agreement.value, body.risk_score, body.classification.value)
    return VerdictFeedbackResponse(recorded=True, total_feedback=total)

@app.get("/feedback/accuracy", response_model=VerdictAccuracyResponse)
@limiter.limit("60/minute")
async def verdict_accuracy(request: Request, days: int = 30):
    """How often the detection pipeline has been agreeing with reality.

    Aggregate counts only. Surfaced publicly on purpose: an accuracy figure the
    user can actually see is worth more than one asserted in marketing copy.
    """
    days = max(1, min(days, 365))
    try:
        conn = sqlite3.connect(str(DB_PATH))
        cur = conn.cursor()
        cur.execute(
            f"""SELECT classification, agreement, COUNT(*) FROM verdict_feedback
                WHERE created_at >= datetime('now', '-{days} days')
                GROUP BY classification, agreement""",
        )
        rows = cur.fetchall()
        conn.close()
    except Exception as e:
        logger.warning(f"Verdict accuracy read error: {e}")
        raise HTTPException(503, "Accuracy stats temporarily unavailable.")

    totals = {"correct": 0, "false_positive": 0, "missed": 0}
    by_classification: dict = {}
    for classification, agreement, count in rows:
        if agreement in totals:
            totals[agreement] += count
        bucket = by_classification.setdefault(
            classification, {"correct": 0, "false_positive": 0, "missed": 0}
        )
        if agreement in bucket:
            bucket[agreement] += count

    total = sum(totals.values())
    return VerdictAccuracyResponse(
        days=days,
        total=total,
        correct=totals["correct"],
        false_positives=totals["false_positive"],
        missed=totals["missed"],
        # No feedback yet is reported as 0%, not as a fabricated 100%.
        accuracy_percent=round(totals["correct"] * 100.0 / total, 1) if total else 0.0,
        by_classification=by_classification,
    )


class WrongAnswerRequest(BaseModel):
    """The user says a verdict was wrong and, after reviewing it, sends the
    text so it can become a test case."""
    text: str = Field(..., min_length=3, max_length=4000)
    shown: ScamClassification
    risk_score: int = Field(..., ge=0, le=100)
    expected: ScamClassification
    note: Optional[str] = Field(default=None, max_length=280)
    source: Optional[str] = Field(default=None, max_length=20)

class ClientErrorRequest(BaseModel):
    error_type: str = Field(..., min_length=1, max_length=120)
    message: str = Field(default="", max_length=1000)
    stack: str = Field(default="", max_length=6000)
    app_version: str = Field(default="", max_length=40)
    platform: str = Field(default="", max_length=40)

ERROR_ALERT_WEBHOOK = os.getenv("ERROR_ALERT_WEBHOOK", "").strip()

@app.post("/feedback/wrong-answer")
@limiter.limit("10/minute")
async def report_wrong_answer(request: Request, body: WrongAnswerRequest):
    """Stores a message the app got wrong, with identifiers masked, so it can
    be reviewed and added to the test suite (see export_reports.py)."""
    text = client_reports.redact(body.text.strip())
    note = client_reports.redact(body.note)[:280] if body.note else None
    try:
        conn = sqlite3.connect(str(DB_PATH))
        cur = conn.cursor()
        cur.execute(
            """INSERT INTO wrong_answer_reports
                   (report_hash, text, shown, risk_score, expected, note, source)
               VALUES (?, ?, ?, ?, ?, ?, ?)
               ON CONFLICT(report_hash) DO UPDATE SET
                   expected = excluded.expected, note = excluded.note,
                   shown = excluded.shown, risk_score = excluded.risk_score""",
            (client_reports.report_hash(text), text, body.shown.value,
             body.risk_score, body.expected.value, note, body.source),
        )
        conn.commit()
        conn.close()
    except Exception as e:
        logger.warning(f"Wrong-answer report write error: {e}")
        raise HTTPException(500, "Failed to record the report.")
    logger.info(f"Wrong-answer report: shown={body.shown.value} expected={body.expected.value}")
    return {"recorded": True}

async def _send_error_alert(summary: str) -> None:
    if not ERROR_ALERT_WEBHOOK:
        return
    try:
        async with httpx.AsyncClient(timeout=8) as client:
            # "content" for Discord, "text" for Slack: both ignore the other.
            await client.post(ERROR_ALERT_WEBHOOK, json={"content": summary, "text": summary})
    except Exception as e:
        logger.warning(f"Error alert webhook failed: {e}")

@app.post("/client-errors")
@limiter.limit("20/minute")
async def report_client_error(request: Request, body: ClientErrorRequest):
    """An unexpected error inside the app. Message text is never sent by the
    app; whatever is here is also masked again on arrival."""
    etype = client_reports.scrub_error_text(body.error_type, 120)
    message = client_reports.scrub_error_text(body.message, 500)
    stack = client_reports.scrub_error_text(body.stack, 4000)
    fp = client_reports.error_fingerprint(etype, stack or message)
    is_new = False
    try:
        conn = sqlite3.connect(str(DB_PATH))
        cur = conn.cursor()
        cur.execute("SELECT 1 FROM client_errors WHERE fingerprint = ?", (fp,))
        is_new = cur.fetchone() is None
        cur.execute(
            """INSERT INTO client_errors
                   (fingerprint, error_type, message, stack, app_version, platform)
               VALUES (?, ?, ?, ?, ?, ?)
               ON CONFLICT(fingerprint) DO UPDATE SET
                   occurrences = occurrences + 1,
                   last_seen = CURRENT_TIMESTAMP,
                   app_version = excluded.app_version""",
            (fp, etype, message, stack, body.app_version, body.platform),
        )
        conn.commit()
        conn.close()
    except Exception as e:
        logger.warning(f"Client error write failed: {e}")
        raise HTTPException(500, "Failed to record the error.")
    if is_new:
        # Shows in the host's logs, and in chat when ERROR_ALERT_WEBHOOK is set.
        logger.error(f"NEW APP ERROR {fp} v{body.app_version} {body.platform}: {etype}: {message[:200]}")
        await _send_error_alert(
            f"ScamShield app error (new): {etype}\n{message[:300]}\n"
            f"version {body.app_version or '?'} on {body.platform or '?'} · id {fp}"
        )
    return {"recorded": True, "new": is_new}

@app.get("/api/wrong-answers")
async def list_wrong_answers(request: Request, status: str = "new", limit: int = 100):
    await verify_admin_auth(request)
    limit = max(1, min(limit, 500))
    conn = sqlite3.connect(str(DB_PATH))
    cur = conn.cursor()
    cur.execute(
        """SELECT id, text, shown, risk_score, expected, note, source, status, created_at
           FROM wrong_answer_reports WHERE status = ? ORDER BY id DESC LIMIT ?""",
        (status, limit),
    )
    keys = ["id", "text", "shown", "risk_score", "expected", "note", "source", "status", "created_at"]
    rows = [dict(zip(keys, r)) for r in cur.fetchall()]
    conn.close()
    return rows

@app.get("/api/client-errors")
async def list_client_errors(request: Request, limit: int = 50):
    await verify_admin_auth(request)
    limit = max(1, min(limit, 200))
    conn = sqlite3.connect(str(DB_PATH))
    cur = conn.cursor()
    cur.execute(
        """SELECT fingerprint, error_type, message, stack, app_version, platform,
                  occurrences, first_seen, last_seen
           FROM client_errors ORDER BY last_seen DESC LIMIT ?""",
        (limit,),
    )
    keys = ["fingerprint", "error_type", "message", "stack", "app_version", "platform",
            "occurrences", "first_seen", "last_seen"]
    rows = [dict(zip(keys, r)) for r in cur.fetchall()]
    conn.close()
    return rows

@app.get("/trends")
@limiter.limit("60/minute")
async def scam_trends(request: Request, days: int = 7):
    """What is being reported lately, aggregated by scam category.

    Built from community reports rather than a curated feed, so it reflects
    what users are actually hitting this week. Only aggregate counts are
    returned — never the reported indicators themselves, which would turn a
    "what's going around" feed into a directory of live scam numbers.
    """
    days = max(1, min(days, 90))
    try:
        conn = sqlite3.connect(str(DB_PATH))
        cur = conn.cursor()
        cur.execute(
            f"""SELECT COALESCE(NULLIF(TRIM(category), ''), 'Uncategorised') AS category,
                       SUM(report_count) AS reports,
                       COUNT(*)          AS distinct_indicators
                FROM scam_reports
                WHERE last_reported >= datetime('now', '-{days} days')
                GROUP BY 1
                ORDER BY reports DESC
                LIMIT 20"""
        )
        rows = cur.fetchall()
        conn.close()
    except Exception as e:
        logger.warning(f"Trend query error: {e}")
        raise HTTPException(503, "Trend data is temporarily unavailable.")

    trends = [
        {"category": r[0], "reports": int(r[1] or 0), "distinct_indicators": int(r[2] or 0)}
        for r in rows
    ]
    return {
        "window_days": days,
        "total_reports": sum(t["reports"] for t in trends),
        "trends": trends,
    }

@app.get("/dashboard")
async def get_dashboard(request: Request):
    await verify_admin_auth(request)
    dash_path = BASE_DIR / "static" / "dashboard.html"
    if not dash_path.exists():
        raise HTTPException(404, "Dashboard HTML file not found.")
    return FileResponse(dash_path)

@app.get("/api/audit-logs")
async def get_audit_logs(request: Request, limit: int = 50):
    await verify_admin_auth(request)
    cleanup_audit_logs()

    # Server-side limit validation & bounding (PHASE 4)
    if limit < 1:
        limit = 1
    elif limit > 100:
        limit = 100
        
    logs = []
    try:
        conn = sqlite3.connect(str(DB_PATH))
        cur = conn.cursor()
        # Parameterized query preventing SQL injection
        cur.execute("SELECT timestamp, event_type, target, risk_score, risk_level FROM audit_logs ORDER BY id DESC LIMIT ?", (limit,))
        for row in cur.fetchall():
            # Redact secrets / tokens from audit log target outputs (PHASE 3)
            clean_target = re.sub(r"(AIzaSy[0-9A-Za-z\-_]{30,}|sk-[a-zA-Z0-9]{20,}|AKIA[A-Z0-9]{16})", "[REDACTED_SECRET]", str(row[2]))
            logs.append({
                "timestamp": row[0],
                "event_type": row[1],
                "target": clean_target[:150],
                "risk_score": row[3],
                "risk_level": row[4],
            })
        conn.close()
    except Exception as e:
        logger.warning(f"Error fetching audit logs: {e}")
    return logs

@app.delete("/api/audit-logs")
async def delete_audit_logs(request: Request):
    """Admin-only erasure of all stored audit-log rows (message excerpts,
    filenames). Supports the right-to-erasure / data-minimisation controls
    documented in DPDP_COMPLIANCE.md — there is no per-user scoping because
    this table has never recorded any user/account identifier (see
    DPDP_AUDIT.md §4)."""
    await verify_admin_auth(request)
    try:
        conn = sqlite3.connect(str(DB_PATH))
        cur = conn.cursor()
        cur.execute("DELETE FROM audit_logs")
        deleted = cur.rowcount
        conn.commit()
        conn.close()
        logger.info(f"Admin purge: removed {deleted} audit_logs row(s).")
        return {"deleted": deleted}
    except Exception as e:
        logger.warning(f"Error deleting audit logs: {e}")
        raise HTTPException(500, "Failed to delete audit logs.")

@app.post("/scan-batch")
@limiter.limit("10/minute")
async def scan_batch(request: Request, files: List[UploadFile] = File(...)):
    if len(files) > MAX_BATCH_FILES:
        raise HTTPException(400, f"Too many files in one batch (max {MAX_BATCH_FILES}).")
    results = []
    for file in files:
        if not (file.filename or "").lower().endswith(".apk"):
            results.append({"filename": file.filename, "status": "skipped", "reason": "Not a .apk file"})
            continue
        contents = await file.read(MAX_APK_SIZE + 1)
        if len(contents) > MAX_APK_SIZE:
            results.append({"filename": file.filename, "status": "skipped", "reason": "File exceeds 100MB limit"})
            continue
        if contents and _is_android_package(contents):
            tmp = tempfile.NamedTemporaryFile(delete=False, suffix=".apk")
            try:
                tmp.write(contents)
                tmp.close()
                report = await analyze_apk_file(tmp.name, len(contents))
                log_audit_event("batch_apk", file.filename or "batch.apk", report["risk"]["score"], report["risk"]["level"])
                results.append({"filename": file.filename, "status": "scanned", "report": report})
            except Exception as e:
                # One broken APK must not throw away the other files' results.
                logger.error(f"/scan-batch error on {file.filename}: {e}")
                results.append({"filename": file.filename, "status": "failed", "reason": "Could not analyse this file"})
            finally:
                try:
                    os.unlink(tmp.name)
                except OSError:
                    pass
        else:
            results.append({"filename": file.filename, "status": "skipped", "reason": "Not a valid APK"})
    return {"total_files": len(files), "results": results}

@app.get("/stats")
async def stats():
    audit_count = 0
    try:
        conn = sqlite3.connect(str(DB_PATH))
        cur = conn.cursor()
        cur.execute("SELECT count(*) FROM audit_logs")
        audit_count = cur.fetchone()[0]
        conn.close()
    except Exception:
        pass
    return {
        "total_scans_cached":  len(_SCAN_CACHE),
        "total_audit_events":  audit_count,
        "gemini_available":    AI_AVAILABLE,
        "yara_rules_loaded":   get_yara_rules() is not None,
        "virustotal":          bool(VIRUSTOTAL_API_KEY),
        "safe_browsing":       bool(GOOGLE_SAFE_BROWSING_KEY),
        "abuseipdb":           bool(ABUSEIPDB_API_KEY),
        "androguard":          ANDROGUARD_AVAILABLE,
    }

EMAIL_REGEX = re.compile(r"^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$")

@app.get("/api/v1/breach", response_model=BreachResponse)
@app.get("/breach", response_model=BreachResponse)
@limiter.limit("30/minute")
async def check_email_breach(request: Request, email: str):
    email = email.strip().lower()
    if not EMAIL_REGEX.match(email):
        raise HTTPException(status_code=400, detail="Invalid email format.")

    url = "https://api.xposedornot.com/v1/breach-analytics"
    headers = {}
    if XPOSEDORNOT_API_KEY:
        headers["x-api-key"] = XPOSEDORNOT_API_KEY

    from datetime import datetime, timezone
    async with httpx.AsyncClient(timeout=8.0) as client:
        try:
            # params= percent-encodes the address; a bare "+" in a query string
            # means a space, so user+tag@gmail.com was looked up as "user tag@...".
            response = await client.get(url, params={"email": email}, headers=headers)
        except httpx.TimeoutException:
            raise HTTPException(status_code=504, detail="Breach database request timed out.")
        except httpx.RequestError:
            raise HTTPException(status_code=503, detail="Breach database service unavailable.")

        if response.status_code == 429:
            raise HTTPException(status_code=429, detail="Too many requests. Please try again later.")

        if response.status_code == 404:
            return BreachResponse(
                email=email,
                exposed=False,
                breachCount=0,
                breaches=[],
                source="XposedOrNot",
                checkedAt=datetime.now(timezone.utc).isoformat()
            )

        if response.status_code != 200:
            raise HTTPException(status_code=502, detail="Error communicating with breach database.")

        try:
            data = response.json()
        except ValueError:
            raise HTTPException(status_code=502, detail="Malformed response from breach database.")

        exposed_breaches = data.get("ExposedBreaches")
        if not exposed_breaches or not isinstance(exposed_breaches, dict):
            return BreachResponse(
                email=email,
                exposed=False,
                breachCount=0,
                breaches=[],
                source="XposedOrNot",
                checkedAt=datetime.now(timezone.utc).isoformat()
            )

        breach_details = exposed_breaches.get("breaches_details", [])
        if not isinstance(breach_details, list):
            breach_details = []

        normalized_breaches = []
        for b in breach_details:
            if not isinstance(b, dict):
                continue
            raw_date = b.get("xposed_date") or "unknown"
            if len(raw_date) == 4 and raw_date.isdigit():
                formatted_date = f"{raw_date}-01-01"
            else:
                formatted_date = raw_date

            data_classes_str = b.get("xposed_data") or ""
            data_classes = [d.strip() for d in data_classes_str.split(";") if d.strip()]

            normalized_breaches.append(Breach(
                name=b.get("breach") or "Unknown Breach",
                domain=b.get("domain") or "unknown.com",
                date=formatted_date,
                dataClasses=data_classes
            ))

        return BreachResponse(
            email=email,
            exposed=len(normalized_breaches) > 0,
            breachCount=len(normalized_breaches),
            breaches=normalized_breaches,
            source="XposedOrNot",
            checkedAt=datetime.now(timezone.utc).isoformat()
        )

if __name__ == "__main__":
    import uvicorn
    uvicorn.run("main:app", host="0.0.0.0", port=8000, reload=False)
