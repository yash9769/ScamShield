"""Turns wrong-answer reports into test cases.

    python export_reports.py https://YOUR-SERVER ADMIN_KEY   # list what users sent
    python export_reports.py --db server_audit.db            # or read a local db

Prints JSON in the shape of reported_cases.json. Read each one, check the
expected answer is really right, then paste it into reported_cases.json and
fix the rules until test_reported_cases.py passes. Never paste a case you
have not read: users can be wrong, or try to poison the tests.
"""
import json
import sqlite3
import sys
import urllib.request


def from_server(url: str, key: str):
    req = urllib.request.Request(
        url.rstrip("/") + "/api/wrong-answers?limit=500",
        headers={"X-Admin-Key": key},
    )
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.load(r)


def from_db(path: str):
    cur = sqlite3.connect(path).cursor()
    cur.execute("SELECT text, shown, risk_score, expected, note FROM wrong_answer_reports WHERE status='new'")
    return [dict(zip(["text", "shown", "risk_score", "expected", "note"], r)) for r in cur.fetchall()]


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--db":
        rows = from_db(sys.argv[2])
    elif len(sys.argv) == 3:
        rows = from_server(sys.argv[1], sys.argv[2])
    else:
        sys.exit(__doc__)
    out = [
        {"text": r["text"], "expected": r["expected"],
         "was": f'{r["shown"]} ({r["risk_score"]})', "note": r.get("note") or ""}
        for r in rows
    ]
    print(json.dumps(out, indent=2, ensure_ascii=False))
