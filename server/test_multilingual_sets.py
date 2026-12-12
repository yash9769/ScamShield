"""Regression guard for the multilingual rules (English, Hindi, Marathi, Hinglish).

Scores the rule engine (no AI) on dataset/eval_v2/*.txt. Genuine messages must not be
flagged; scam recall must stay above a floor. The sets were written by the team (not real
victim messages) and several were used while tuning: see docs/MULTILINGUAL_EVAL.md.
"""
import glob
import os
import collections

os.environ.setdefault("ADMIN_API_KEY", "test")
import main  # noqa: E402

ROOT = os.path.join(os.path.dirname(__file__), "..", "dataset", "eval_v2")
FLOORS = {"dev": 0.90, "heldout": 0.95, "blind": 0.90, "final": 0.88, "fresh": 0.70}
MAX_GENUINE_FLAGGED = {"dev": 0, "heldout": 0, "blind": 0, "final": 0, "fresh": 1}


def load(prefix):
    rows = []
    for f in sorted(glob.glob(os.path.join(ROOT, prefix + "_*.txt"))):
        lang = os.path.basename(f)[len(prefix) + 1:-4]
        sec = None
        for line in open(f, encoding="utf-8"):
            line = line.strip()
            if line.startswith("#"):
                sec = line[1:].lower()
            elif line:
                rows.append((lang, sec == "scam", line))
    return rows


def flagged(text):
    return main.heuristic_analyze(text).classification.value in ("suspicious", "scam")


def test_sets_recall_and_false_alarms():
    for prefix, floor in FLOORS.items():
        rows = load(prefix)
        assert rows, prefix
        hit = collections.Counter(); tot = collections.Counter(); fp = []
        for lang, is_scam, text in rows:
            f = flagged(text)
            if is_scam:
                tot[lang] += 1; hit[lang] += f
            elif f:
                fp.append(text)
        assert len(fp) <= MAX_GENUINE_FLAGGED[prefix], (prefix, fp)
        assert sum(hit.values()) / sum(tot.values()) >= floor, (prefix, dict(hit), dict(tot))
        for lang in tot:  # no language may collapse
            assert hit[lang] / tot[lang] >= floor - 0.15, (prefix, lang, hit[lang], tot[lang])
