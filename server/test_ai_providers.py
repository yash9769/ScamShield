"""The AI provider chain, the verdict cache and the "only when unsure" gate.

No keys and no network: providers are served by httpx.MockTransport, or by a
fake SDK call for the Gemini-style path.
"""

import asyncio
import json
import time

import httpx
import pytest

import ai_providers as ap
import main


def _verdict(score=80, summary="Asks for your OTP 482913 and pays to 9876543210."):
    return {
        "classification": "scam",
        "riskScore": score,
        "summary": summary,
        "aiPowered": True,
        "reasons": [{
            "label": "OTP request",
            "description": "It asks you to share OTP 482913.",
            "scoreContribution": 30,
            "iconCategory": "financial",
        }],
    }


def _ok(body=None):
    return httpx.Response(200, json={"choices": [{"message": {"content": json.dumps(body or _verdict())}}]})


def _provider(name, models=("m1",), key="k", json_mode=True):
    return ap.Provider(name=name, label=name.title(), base_url=f"https://{name}.test/v1",
                       api_key=key, models=list(models), json_mode=json_mode)


def _chain(providers, handler, budget=5.0):
    return ap.AIChain(providers, "system", main._parse_ai_reply, budget_seconds=budget,
                      transport=httpx.MockTransport(handler))


def run(coro):
    return asyncio.run(coro)


# ── The chain ────────────────────────────────────────────────────────────────

def test_rate_limited_provider_is_rested_and_the_next_one_answers():
    calls = []

    def handler(request):
        calls.append(request.url.host)
        if request.url.host == "groq.test":
            return httpx.Response(429, headers={"retry-after": "42"})
        return _ok()

    groq, nvidia = _provider("groq"), _provider("nvidia")
    result = run(_chain([groq, nvidia], handler).analyze("hello"))

    assert result.provider == "nvidia"
    assert result.data["riskScore"] == 80
    assert groq.resting(time.monotonic())
    assert 30 < groq.rested_until - time.monotonic() <= 42

    # While it rests, Groq is not asked at all.
    calls.clear()
    run(_chain([groq, nvidia], handler).analyze("hello"))
    assert calls == ["nvidia.test"]


def test_rejected_key_rests_the_provider_for_a_long_time():
    def handler(request):
        if request.url.host == "groq.test":
            return httpx.Response(401)
        return _ok()

    groq = _provider("groq")
    result = run(_chain([groq, _provider("cerebras")], handler).analyze("x"))
    assert result.provider == "cerebras"
    assert groq.rested_until - time.monotonic() > 500
    assert "401" in groq.last_error


def test_a_retired_model_is_skipped_and_the_next_model_is_tried():
    seen = []

    def handler(request):
        model = json.loads(request.content)["model"]
        seen.append(model)
        if model == "old":
            return httpx.Response(404)
        return _ok()

    groq = _provider("groq", models=("old", "new"))
    result = run(_chain([groq], handler).analyze("x"))
    assert result.model == "new"
    assert seen == ["old", "new"]

    seen.clear()
    run(_chain([groq], handler).analyze("x"))
    assert seen == ["new"]  # "old" stays skipped


def test_json_mode_refusal_is_retried_without_it():
    bodies = []

    def handler(request):
        body = json.loads(request.content)
        bodies.append(body)
        if "response_format" in body:
            return httpx.Response(400, json={"error": "response_format unsupported"})
        return _ok()

    result = run(_chain([_provider("cerebras")], handler).analyze("x"))
    assert result.data is not None
    assert "response_format" in bodies[0] and "response_format" not in bodies[1]


def test_gpt_oss_is_asked_for_low_reasoning_and_the_retry_drops_it():
    bodies = []

    def handler(request):
        body = json.loads(request.content)
        bodies.append(body)
        if "reasoning_effort" in body:
            return httpx.Response(400, json={"error": "unknown parameter"})
        return _ok()

    result = run(_chain([_provider("groq", models=("openai/gpt-oss-120b",))], handler).analyze("x"))
    assert result.data is not None
    assert bodies[0]["reasoning_effort"] == "low" and "response_format" in bodies[0]
    assert "reasoning_effort" not in bodies[1] and "response_format" not in bodies[1]


def test_other_models_are_not_sent_a_reasoning_setting():
    bodies = []

    def handler(request):
        bodies.append(json.loads(request.content))
        return _ok()

    run(_chain([_provider("groq", models=("qwen/qwen3.8-27b",))], handler).analyze("x"))
    assert "reasoning_effort" not in bodies[0]


def test_default_models_are_ones_the_free_tiers_still_serve(monkeypatch):
    for name in ("GROQ", "NVIDIA", "CEREBRAS", "GEMINI"):
        monkeypatch.delenv(f"{name}_MODELS", raising=False)
    models = {p.name: p.models for p in ap.build_providers(gemini_call=lambda *a: None)}
    assert models["groq"][0] == "openai/gpt-oss-120b"
    assert models["nvidia"][0] == "openai/gpt-oss-120b"
    assert models["cerebras"] == ["gpt-oss-120b"]
    assert models["gemini"][0] == "gemini-2.5-flash"
    retired = ("llama-3.3-70b-versatile", "llama-3.1-8b-instant", "llama3.1-8b", "gemini-2.0-flash")
    assert not any(m in retired for ms in models.values() for m in ms)

    monkeypatch.setenv("GROQ_MODELS", "a, b")
    assert ap.models_for("groq") == ["a", "b"]


def test_nvidia_is_not_sent_json_mode():
    bodies = []

    def handler(request):
        bodies.append(json.loads(request.content))
        return _ok()

    providers = ap.build_providers()
    nvidia = next(p for p in providers if p.name == "nvidia")
    nvidia.api_key = "nvapi-test"
    nvidia.base_url = "https://nvidia.test/v1"
    run(_chain([nvidia], handler).analyze("x"))
    assert "response_format" not in bodies[0]


def test_an_unreadable_answer_moves_on_instead_of_crashing():
    def handler(request):
        if request.url.host == "groq.test":
            return httpx.Response(200, json={"choices": [{"message": {"content": "I think it's a scam!"}}]})
        return _ok()

    result = run(_chain([_provider("groq"), _provider("nvidia")], handler).analyze("x"))
    assert result.provider == "nvidia"


def test_every_provider_failing_gives_no_verdict():
    result = run(_chain([_provider("groq"), _provider("nvidia")],
                        lambda r: httpx.Response(503)).analyze("x"))
    assert result.data is None
    assert result.tried == ["groq:m1", "nvidia:m1"]


def test_providers_without_a_key_are_not_called():
    calls = []

    def handler(request):
        calls.append(request.url.host)
        return _ok()

    result = run(_chain([_provider("groq", key=""), _provider("nvidia")], handler).analyze("x"))
    assert calls == ["nvidia.test"] and result.provider == "nvidia"


def test_time_budget_stops_the_chain_before_the_app_gives_up():
    async def slow(model, system, user, timeout):
        await asyncio.sleep(10)
        return json.dumps(_verdict())

    slow_provider = ap.Provider(name="gemini", label="Gemini", models=["g"], call=slow)
    chain = ap.AIChain([slow_provider], "system", main._parse_ai_reply, budget_seconds=1.5)
    start = time.monotonic()
    result = run(chain.analyze("x"))
    assert result.data is None
    assert time.monotonic() - start < 3
    assert slow_provider.resting(time.monotonic())


def test_sdk_quota_errors_rest_the_provider():
    async def exhausted(model, system, user, timeout):
        raise RuntimeError("429 RESOURCE_EXHAUSTED: quota")

    gemini = ap.Provider(name="gemini", label="Gemini", models=["g"], call=exhausted)
    chain = ap.AIChain([gemini], "system", main._parse_ai_reply, budget_seconds=3)
    assert run(chain.analyze("x")).data is None
    assert gemini.resting(time.monotonic())


def test_provider_order_and_keys_come_from_the_environment(monkeypatch):
    monkeypatch.setenv("AI_PROVIDER_ORDER", "cerebras,groq")
    monkeypatch.setenv("CEREBRAS_API_KEY", "csk-test")
    monkeypatch.delenv("GROQ_API_KEY", raising=False)
    monkeypatch.setenv("GEMINI_API_KEY", "gsk_legacy")  # older deployments
    providers = ap.build_providers()
    assert [p.name for p in providers] == ["cerebras", "groq"]
    assert providers[0].api_key == "csk-test"
    assert providers[1].api_key == "gsk_legacy"


def test_probe_reports_each_provider_without_leaking_keys():
    out = run(_chain([_provider("groq", key="secret-key"), _provider("nvidia", key="")],
                     lambda r: _ok()).probe())
    assert out["ai_groq"]["ok"] is True
    assert out["ai_nvidia"] == {"ok": False, "detail": "No Nvidia key set on the server."}
    assert "secret-key" not in json.dumps(out)


def test_probe_fails_a_provider_whose_reply_is_not_a_verdict():
    out = run(_chain([_provider("groq")], lambda r: httpx.Response(
        200, json={"choices": [{"message": {"content": '{"ok": true}'}}]})).probe())
    assert out["ai_groq"]["ok"] is False


# ── The cache ────────────────────────────────────────────────────────────────

def test_same_scam_with_different_numbers_shares_a_cache_entry():
    a = ap.cache_key("Share OTP 482913 with our agent. Call 9876543210")
    b = ap.cache_key("share otp  551203 with our agent.   call 9123456780")
    c = ap.cache_key("Share OTP 482913 with our friend")
    assert a == b != c


def test_cached_explanations_never_carry_another_persons_numbers():
    cache = ap.VerdictCache(max_items=10, ttl_seconds=60)
    cache.put("k", _verdict())
    got = cache.get("k")
    text = json.dumps(got)
    assert "482913" not in text and "9876543210" not in text
    assert got["riskScore"] == 80 and got["reasons"][0]["scoreContribution"] == 30


def test_cache_expires_and_evicts_the_oldest():
    cache = ap.VerdictCache(max_items=2, ttl_seconds=60)
    cache.put("a", _verdict())
    cache.put("b", _verdict())
    cache.get("a")  # a is now most recent
    cache.put("c", _verdict())
    assert cache.get("b") is None and cache.get("a") and cache.get("c")

    short = ap.VerdictCache(max_items=2, ttl_seconds=0.01)
    short.put("a", _verdict())
    time.sleep(0.02)
    assert short.get("a") is None


# ── The gate ─────────────────────────────────────────────────────────────────

def test_gate_modes():
    assert ap.needs_ai(10, "smart") and ap.needs_ai(50, "smart")
    assert not ap.needs_ai(65, "smart") and not ap.needs_ai(100, "smart")
    assert ap.needs_ai(100, "always")
    assert not ap.needs_ai(10, "off")


GENUINE = [
    "Your OTP for login is 551203. Do not share it with anyone. -SBI",
    "Rs 2,500 debited from A/c XX1234 on 03-Dec via UPI. Not you? Call 1800 1234.",
    "Your Amazon order #402-1234567 has been shipped and will arrive Friday.",
    "Hey, are we still on for lunch tomorrow at 1?",
    "Reminder: your electricity bill of Rs 840 is due on 10 Dec. Pay on the official app.",
]


@pytest.mark.parametrize("text", GENUINE)
def test_genuine_messages_are_never_judged_by_rules_alone(text):
    # The rules may only skip the AI when they are sure it is a scam. A real
    # message they are sure about would be a false alarm nobody double-checks.
    assert ap.needs_ai(main.heuristic_analyze(text).riskScore, "smart")


# ── The pipeline in main.py ──────────────────────────────────────────────────

class _FakeChain:
    def __init__(self, data):
        self.data = data
        self.calls = 0
        self.configured = [object()]

    async def analyze(self, text):
        self.calls += 1
        return ap.ChainResult(self.data, "fake", "m", ["fake:m"])


@pytest.fixture
def fake_chain(monkeypatch):
    def install(data):
        chain = _FakeChain(data)
        monkeypatch.setattr(main, "AI_CHAIN", chain)
        monkeypatch.setattr(main, "AI_CACHE", ap.VerdictCache(100, 3600))
        monkeypatch.setenv("AI_MODE", "smart")
        return chain
    return install


def test_firm_scams_skip_the_ai(fake_chain):
    chain = fake_chain(main._parse_ai_reply(json.dumps(_verdict())))
    text = ("URGENT: Your SBI account is blocked. Share OTP 482913 with our agent "
            "immediately or your account will be closed. Update KYC at http://sbi-kyc-update.xyz")
    assert main.heuristic_analyze(text).riskScore >= 65
    result = run(main.analyze_text(text))
    assert chain.calls == 0 and result.aiPowered is False


def test_unsure_messages_ask_the_ai_once_then_use_the_cache(fake_chain):
    chain = fake_chain(main._parse_ai_reply(json.dumps(_verdict(score=72))))
    first = run(main.analyze_text("Hi mom, my phone broke. This is my new number 98765 43210."))
    second = run(main.analyze_text("Hi mom, my phone broke. This is my new number 91234 56789."))
    assert chain.calls == 1
    assert first.aiPowered and second.aiPowered
    assert first.classification.value == second.classification.value == "scam"


def test_no_ai_answer_falls_back_to_the_rules(fake_chain):
    chain = fake_chain(None)
    text = "Hey, are we still on for lunch tomorrow at 1?"
    result = run(main.analyze_text(text))
    assert chain.calls == 1
    assert result.aiPowered is False
    assert result.riskScore == main.heuristic_analyze(text).riskScore


def test_ai_label_follows_its_score():
    data = _verdict(score=40)
    data["classification"] = "scam"  # the model's word disagrees with its score
    assert main._parse_ai_reply(json.dumps(data))["classification"] == "suspicious"
