"""Runs server/message_corpus.json through the heuristic engine.

The Dart rules (lib/services/scam_detector.dart) run the same file in
test/data/message_corpus_test.dart, which is what keeps the two in step.
The messages are written from common scam patterns, not collected from real
victims.
"""

import json
import os

import pytest

os.environ.setdefault("ADMIN_API_KEY", "test-admin-key")

import main  # noqa: E402

_CORPUS = json.load(open(os.path.join(os.path.dirname(__file__), "message_corpus.json"), encoding="utf-8"))


def _cls(text):
    c = main.heuristic_analyze(text).classification
    return getattr(c, "value", c)


def test_corpus_size():
    assert len(_CORPUS["scam"]) >= 40 and len(_CORPUS["genuine"]) >= 30


@pytest.mark.parametrize("text", _CORPUS["scam"])
def test_scam_is_flagged(text):
    assert _cls(text) != "safe"


@pytest.mark.parametrize("text", _CORPUS["genuine"])
def test_genuine_is_left_alone(text):
    assert _cls(text) == "safe"
