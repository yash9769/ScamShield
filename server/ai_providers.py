"""AI verdicts from free-tier providers, used sparingly.

Every free AI tier has a small rate limit, so the server stays inside them by
asking an AI less often and by spreading the asks over several providers:

1. **Only when unsure.** The rule engine runs first. When it is already sure a
   message is a scam (score 65 or more), the AI is not asked. It is asked when
   the rules say "maybe" or "safe", because that is where the rules miss scams.
2. **A cache.** Scam SMS are sent to thousands of people with only the numbers
   changed. A verdict is cached under a hash of the message with its digits
   masked, so the second person to paste the same scam gets the answer
   without an AI call. The cache is in memory only: no message text or
   explanation is ever written to disk, and a cached explanation has every
   run of digits masked so one person's OTP or phone number is never shown
   to someone else.
3. **A chain.** Groq, NVIDIA, Cerebras and Gemini are tried in order. A
   provider that answers "slow down" (429) or fails is rested for a while and
   the next one is asked, all inside a time budget that is shorter than the
   app's own 10 second timeout, so the app never gives up first.

Groq, NVIDIA and Cerebras speak the OpenAI chat-completions protocol, so one
client covers all three; Gemini goes through its own SDK.
"""

from __future__ import annotations

import asyncio
import hashlib
import json
import logging
import os
import re
import time
from collections import OrderedDict
from dataclasses import dataclass, field
from typing import Any, Awaitable, Callable, Optional

import httpx

logger = logging.getLogger("scamshield.ai")


# Default models, best first. The free catalogues change often (Groq and
# Cerebras retired Llama 3.3 and 3.1 in 2026; Google shut Gemini 2.0 Flash), so
# each list can be replaced with GROQ_MODELS, NVIDIA_MODELS, CEREBRAS_MODELS or
# GEMINI_MODELS. A model a provider no longer serves is skipped for an hour.
DEFAULT_MODELS = {
    "groq": "openai/gpt-oss-120b,qwen/qwen3.8-27b",
    "nvidia": "openai/gpt-oss-120b,meta/llama-3.3-70b-instruct",
    "cerebras": "gpt-oss-120b",
    "gemini": "gemini-2.5-flash,gemini-2.5-flash-lite",
}


def models_for(provider: str) -> list[str]:
    return _env_list(f"{provider.upper()}_MODELS", DEFAULT_MODELS[provider])


def _env_list(name: str, default: str) -> list[str]:
    raw = os.getenv(name, "").strip() or default
    return [p.strip() for p in raw.split(",") if p.strip()]


def _env_float(name: str, default: float) -> float:
    try:
        return float(os.getenv(name, "") or default)
    except ValueError:
        return default


def _env_int(name: str, default: int) -> int:
    try:
        return int(os.getenv(name, "") or default)
    except ValueError:
        return default


# ── Providers ────────────────────────────────────────────────────────────────

@dataclass
class Provider:
    """One AI service. `call` is set for SDK-based providers (Gemini)."""

    name: str
    label: str
    models: list[str]
    base_url: str = ""
    api_key: str = ""
    json_mode: bool = True
    call: Optional[Callable[[str, str, str, float], Awaitable[str]]] = None
    rested_until: float = 0.0
    dead_models: dict[str, float] = field(default_factory=dict)
    last_error: str = ""

    @property
    def configured(self) -> bool:
        return bool(self.api_key) or self.call is not None

    def resting(self, now: float) -> bool:
        return now < self.rested_until

    def rest(self, seconds: float, reason: str) -> None:
        self.rested_until = max(self.rested_until, time.monotonic() + seconds)
        self.last_error = reason
        logger.warning("AI provider %s rested %.0fs: %s", self.name, seconds, reason)


class ProviderError(Exception):
    """A provider failed. `rest_for` says how long to leave it alone;
    `model_gone` means only this model is unusable, not the whole provider."""

    def __init__(self, message: str, rest_for: float = 0.0, model_gone: bool = False):
        super().__init__(message)
        self.rest_for = rest_for
        self.model_gone = model_gone


def _retry_after(resp: httpx.Response, default: float) -> float:
    try:
        return min(300.0, max(1.0, float(resp.headers.get("retry-after", default))))
    except ValueError:
        return default


async def _openai_chat(
    client: httpx.AsyncClient,
    provider: Provider,
    model: str,
    system: str,
    user: str,
    timeout: float,
    max_tokens: int = 900,
) -> str:
    """One chat-completions request. Returns the reply text or raises
    ProviderError describing what to do about the failure."""
    body: dict[str, Any] = {
        "model": model,
        "messages": [
            {"role": "system", "content": system},
            {"role": "user", "content": user},
        ],
        "temperature": 0.1,
        "max_tokens": max_tokens,
    }
    # Optional settings a model may refuse with a 400; the retry drops them.
    extras: dict[str, Any] = {}
    if provider.json_mode:
        extras["response_format"] = {"type": "json_object"}
    if "gpt-oss" in model:
        # gpt-oss reasons before it answers. "low" is about three times faster
        # than the default, uses a third of the tokens, and judged the test
        # messages the same way.
        extras["reasoning_effort"] = "low"
    for attempt in range(2):
        for k in ("response_format", "reasoning_effort"):
            body.pop(k, None)
        body.update(extras)
        try:
            resp = await client.post(
                f"{provider.base_url}/chat/completions",
                headers={"Authorization": f"Bearer {provider.api_key}"},
                json=body,
                timeout=timeout,
            )
        except httpx.TimeoutException:
            raise ProviderError("timed out", rest_for=20)
        except httpx.HTTPError as e:
            raise ProviderError(f"network error: {type(e).__name__}", rest_for=30)

        if resp.status_code == 200:
            try:
                return resp.json()["choices"][0]["message"]["content"] or ""
            except (KeyError, IndexError, ValueError, TypeError):
                raise ProviderError("unreadable reply", rest_for=0)
        if resp.status_code == 400 and extras and attempt == 0:
            # Some models reject JSON mode or the reasoning setting; the prompt
            # still asks for JSON, so try once more without them.
            extras = {}
            continue
        if resp.status_code == 429:
            raise ProviderError("rate limited (429)", rest_for=_retry_after(resp, 60))
        if resp.status_code in (401, 403):
            raise ProviderError(f"key rejected ({resp.status_code})", rest_for=600)
        if resp.status_code == 404:
            raise ProviderError(f"model {model} not found", model_gone=True)
        if resp.status_code >= 500:
            raise ProviderError(f"server error ({resp.status_code})", rest_for=30)
        raise ProviderError(f"HTTP {resp.status_code}", model_gone=resp.status_code == 400)
    raise ProviderError("request refused", model_gone=True)


def build_providers(gemini_call=None) -> list[Provider]:
    """The provider list from the environment, in AI_PROVIDER_ORDER."""
    groq_key = os.getenv("GROQ_API_KEY", "").strip()
    legacy = os.getenv("GEMINI_API_KEY", "").strip()
    if not groq_key and legacy.startswith("gsk_"):
        # Older deployments put a Groq key in GEMINI_API_KEY.
        groq_key = legacy

    known = {
        "groq": Provider(
            name="groq",
            label="Groq",
            base_url="https://api.groq.com/openai/v1",
            api_key=groq_key,
            models=models_for("groq"),
        ),
        "nvidia": Provider(
            name="nvidia",
            label="NVIDIA",
            base_url="https://integrate.api.nvidia.com/v1",
            api_key=os.getenv("NVIDIA_API_KEY", "").strip(),
            models=models_for("nvidia"),
            # NVIDIA's hosted models do not all accept JSON mode.
            json_mode=False,
        ),
        "cerebras": Provider(
            name="cerebras",
            label="Cerebras",
            base_url="https://api.cerebras.ai/v1",
            api_key=os.getenv("CEREBRAS_API_KEY", "").strip(),
            models=models_for("cerebras"),
        ),
        "gemini": Provider(
            name="gemini",
            label="Gemini",
            models=models_for("gemini"),
            call=gemini_call,
        ),
    }
    order = _env_list("AI_PROVIDER_ORDER", "groq,nvidia,cerebras,gemini")
    return [known[n] for n in order if n in known]


# ── Cache ────────────────────────────────────────────────────────────────────

_DIGITS = re.compile(r"\d+")
_LONG_DIGITS = re.compile(r"\d{3,}")


def cache_key(text: str) -> str:
    """Same message with different numbers (OTP, amount, phone) → same key."""
    norm = _DIGITS.sub("#", " ".join(text.lower().split()))
    return hashlib.sha256(norm.encode("utf-8")).hexdigest()


def _mask_digits(value: Any) -> Any:
    if isinstance(value, str):
        return _LONG_DIGITS.sub(lambda m: "•" * min(len(m.group(0)), 6), value)
    if isinstance(value, list):
        return [_mask_digits(v) for v in value]
    if isinstance(value, dict):
        return {k: (_mask_digits(v) if k in ("summary", "reasons", "label", "description") else v)
                for k, v in value.items()}
    return value


class VerdictCache:
    """A small in-memory LRU with expiry. Values are plain dicts."""

    def __init__(self, max_items: int, ttl_seconds: float):
        self.max_items = max(0, max_items)
        self.ttl = ttl_seconds
        self._items: OrderedDict[str, tuple[float, dict]] = OrderedDict()
        self.hits = 0
        self.misses = 0

    def get(self, key: str) -> Optional[dict]:
        item = self._items.get(key)
        if item is None or item[0] < time.monotonic():
            if item is not None:
                self._items.pop(key, None)
            self.misses += 1
            return None
        self._items.move_to_end(key)
        self.hits += 1
        return json.loads(json.dumps(item[1]))

    def put(self, key: str, value: dict) -> None:
        if self.max_items == 0:
            return
        self._items[key] = (time.monotonic() + self.ttl, _mask_digits(value))
        self._items.move_to_end(key)
        while len(self._items) > self.max_items:
            self._items.popitem(last=False)

    def __len__(self) -> int:
        return len(self._items)


# ── The chain ────────────────────────────────────────────────────────────────

@dataclass
class ChainResult:
    data: Optional[dict]
    provider: str = ""
    model: str = ""
    tried: list[str] = field(default_factory=list)


PROBE_MESSAGE = "Reminder: your library book is due back on Friday."


class AIChain:
    def __init__(
        self,
        providers: list[Provider],
        system_prompt: str,
        parse: Callable[[str], dict],
        budget_seconds: float = 7.5,
        transport: Optional[httpx.AsyncBaseTransport] = None,
    ):
        self.providers = providers
        self.system_prompt = system_prompt
        self.parse = parse
        self.budget = budget_seconds
        self.transport = transport

    @property
    def configured(self) -> list[Provider]:
        return [p for p in self.providers if p.configured]

    def _client(self) -> httpx.AsyncClient:
        return httpx.AsyncClient(transport=self.transport) if self.transport else httpx.AsyncClient()

    async def _ask(self, client, provider, model, user, timeout) -> str:
        if provider.call is not None:
            try:
                return await asyncio.wait_for(
                    provider.call(model, self.system_prompt, user, timeout), timeout
                )
            except asyncio.TimeoutError:
                raise ProviderError("timed out", rest_for=20)
            except ProviderError:
                raise
            except Exception as e:  # SDK errors carry the status in the text
                msg = str(e).upper()
                if "RESOURCE_EXHAUSTED" in msg or "429" in msg or "QUOTA" in msg:
                    raise ProviderError("rate limited", rest_for=60)
                if "NOT_FOUND" in msg or "404" in msg:
                    raise ProviderError(f"model {model} not found", model_gone=True)
                if "PERMISSION" in msg or "API_KEY" in msg or "401" in msg or "403" in msg:
                    raise ProviderError("key rejected", rest_for=600)
                raise ProviderError(f"error: {type(e).__name__}", rest_for=30)
        return await _openai_chat(client, provider, model, self.system_prompt, user, timeout)

    async def analyze(self, text: str) -> ChainResult:
        """Asks each configured provider in turn until one returns a verdict
        that parses, or the time budget runs out."""
        deadline = time.monotonic() + self.budget
        tried: list[str] = []
        user = f"Analyse this for scam indicators:\n\n{text}"
        async with self._client() as client:
            for provider in self.configured:
                now = time.monotonic()
                if provider.resting(now):
                    continue
                for model in provider.models:
                    if provider.dead_models.get(model, 0) > now:
                        continue
                    remaining = deadline - time.monotonic()
                    if remaining < 1.0:
                        return ChainResult(None, tried=tried)
                    tried.append(f"{provider.name}:{model}")
                    try:
                        raw = await self._ask(client, provider, model, user, min(remaining, 6.0))
                        data = self.parse(raw)
                        provider.last_error = ""
                        return ChainResult(data, provider.name, model, tried)
                    except ProviderError as e:
                        if e.model_gone:
                            provider.dead_models[model] = time.monotonic() + 3600
                            provider.last_error = str(e)
                            continue
                        if e.rest_for:
                            provider.rest(e.rest_for, str(e))
                        else:
                            provider.last_error = str(e)
                        break  # next provider
                    except Exception as e:  # reply was not valid JSON
                        provider.last_error = f"unusable answer: {type(e).__name__}"
                        logger.warning("AI %s:%s gave an unusable answer", provider.name, model)
                        continue
        return ChainResult(None, tried=tried)

    async def probe(self) -> dict[str, dict]:
        """For /selftest: a tiny request to each configured provider."""
        out: dict[str, dict] = {}
        async with self._client() as client:
            for p in self.providers:
                key = f"ai_{p.name}"
                if not p.configured:
                    out[key] = {"ok": False, "detail": f"No {p.label} key set on the server."}
                    continue
                model = p.models[0]
                try:
                    # A harmless message through the real prompt: the check
                    # passes only if the reply is a verdict the app can show.
                    raw = await self._ask(client, p, model, PROBE_MESSAGE, 8.0)
                    try:
                        self.parse(raw)
                        out[key] = {"ok": True, "detail": f"{model} answered."}
                    except Exception:
                        out[key] = {"ok": False, "detail": f"{model} replied, but not with a verdict."}
                except ProviderError as e:
                    out[key] = {"ok": False, "detail": f"{model}: {e}"}
                except Exception as e:
                    out[key] = {"ok": False, "detail": f"{model}: {type(e).__name__}"}
        return out


# ── The gate ─────────────────────────────────────────────────────────────────

def ai_mode() -> str:
    """smart (default): skip the AI when the rules are already sure it is a
    scam. always: ask the AI for every message. off: rules only."""
    mode = os.getenv("AI_MODE", "smart").strip().lower()
    return mode if mode in ("smart", "always", "off") else "smart"


SURE_SCAM_SCORE = _env_int("AI_SKIP_ABOVE_SCORE", 65)


def needs_ai(rule_score: int, mode: Optional[str] = None) -> bool:
    mode = mode or ai_mode()
    if mode == "off":
        return False
    if mode == "always":
        return True
    # The rules are only trusted when they are sure it is a scam: on "safe"
    # and "suspicious" they miss too many real scams to stand alone.
    return rule_score < SURE_SCAM_SCORE


def default_cache() -> VerdictCache:
    return VerdictCache(
        max_items=_env_int("AI_CACHE_MAX_ITEMS", 5000),
        ttl_seconds=_env_float("AI_CACHE_TTL_HOURS", 24.0) * 3600,
    )


def default_budget() -> float:
    return _env_float("AI_TIME_BUDGET_SECONDS", 7.5)
