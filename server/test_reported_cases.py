"""Messages real users reported as wrong, once reviewed and fixed.

Add a case to reported_cases.json only after reading it (see
export_reports.py). Each one then guards the rules from regressing.
"""
import json
from pathlib import Path

import pytest

import main

CASES = json.loads((Path(__file__).parent / "reported_cases.json").read_text("utf-8"))


@pytest.mark.parametrize("case", CASES, ids=lambda c: c["text"][:40])
def test_reported_case(case):
    result = main.heuristic_analyze(case["text"])
    got = result.classification.value
    if case["expected"] == "safe":
        assert got == "safe", result.reasons
    else:
        assert got in ("suspicious", "scam") and (
            case["expected"] != "scam" or got == "scam"
        ), (got, result.risk_score)
