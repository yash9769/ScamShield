"""Multilingual scam rules (English, Hindi, Marathi, Hinglish) driven by scam_lexicon.json.

The same JSON is compiled into lib/services/scam_lexicon.dart, so the phone and the
server apply identical rules. Source: tool/gen_lexicon.py.
"""
import json
import os
import re
from functools import lru_cache

_SPEC = json.load(open(os.path.join(os.path.dirname(__file__), "scam_lexicon.json"), encoding="utf-8"))


def _compile(stem: str):
    if stem.startswith("re:"):
        return re.compile(stem[3:])
    if stem.isascii():
        end = stem.endswith("$")
        body = re.escape(stem[:-1] if end else stem)
        return re.compile(r"(?<![a-z0-9])" + body + (r"(?![a-z0-9])" if end else ""))
    return stem  # plain substring


_CONCEPTS = {k: [_compile(s) for s in v] for k, v in _SPEC["concepts"].items()}


def concepts_in(text: str) -> set:
    lower = text.lower()
    found = set()
    for name, pats in _CONCEPTS.items():
        for p in pats:
            if (p in lower) if isinstance(p, str) else p.search(lower):
                found.add(name)
                break
    return found


def fired_rules(text: str):
    """Returns (rules that fired, concept set)."""
    c = concepts_in(text)
    has_link = "LINK" in c
    out = []
    for r in _SPEC["rules"]:
        if not all(x in c for x in r["all"]):
            continue
        if r["any"] and not any(x in c for x in r["any"]):
            continue
        if any(x in c for x in r["none"]):
            continue
        if r["needs_link"] and not has_link:
            continue
        out.append(r)
    return out, c


def cap_for(c: set, has_real_link: bool, any_rule: bool):
    """Score ceiling for warnings, maintenance notices and delivered codes (or None)."""
    for cap in _SPEC["caps"]:
        if not all(x in c for x in cap["all"]):
            continue
        if any(x in c for x in cap.get("none", [])):
            continue
        if cap.get("unless_link") and has_real_link:
            continue
        if cap.get("unless_rule") and any_rule:
            continue
        return cap["max"]
    return None


def boosts_for(c: set):
    """Extra points when a rule has already fired and pressure + a way to act are present."""
    return [b for b in _SPEC.get("boosts", [])
            if all(x in c for x in b["all"]) and (not b["any"] or any(x in c for x in b["any"]))]
