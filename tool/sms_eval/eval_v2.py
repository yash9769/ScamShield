"""Scores both rule engines (server Python, phone Dart) on dataset/eval_v2/<prefix>_*.txt.

Usage: python3 tool/sms_eval/eval_v2.py heldout|dev [--no-phone]
Files: <prefix>_en.txt, _hi.txt, _mr.txt, _hinglish.txt with '#SCAM' / '#HAM' sections.
Flagged = Suspicious or Scam. Prints recall (scams flagged) and false alarms per language.
"""
import glob, json, os, subprocess, sys, collections
root = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
prefix = sys.argv[1]
rows = []
for f in sorted(glob.glob(os.path.join(root, "dataset/eval_v2", prefix + "_*.txt"))):
    lang = os.path.basename(f)[len(prefix) + 1:-4]
    sec = None
    for l in open(f, encoding="utf-8"):
        l = l.strip()
        if l.startswith("#"):
            sec = l[1:].lower()
        elif l:
            rows.append({"text": l, "label": "scam" if sec == "scam" else "legit", "src": lang})
tmp = "/tmp/ev"; os.makedirs(tmp, exist_ok=True)
inp = f"{tmp}/{prefix}.jsonl"
with open(inp, "w", encoding="utf-8") as fh:
    for r in rows: fh.write(json.dumps(r, ensure_ascii=False) + "\n")

def server():
    sys.path.insert(0, os.environ.get("SERVER_DIR", os.path.join(root, "server")))
    os.chdir(os.environ.get("SERVER_DIR", os.path.join(root, "server")))
    import main
    out = []
    for r in rows:
        x = main.heuristic_analyze(r["text"])
        c = x.classification.value if hasattr(x.classification, "value") else str(x.classification)
        out.append({"c": str(c).lower(), "s": x.riskScore})
    return out

def phone():
    out = f"{tmp}/{prefix}_phone.jsonl"
    env = dict(os.environ, EVAL_IN=inp, EVAL_OUT=out)
    subprocess.run(["flutter", "test", "tool/sms_eval/eval_phone_test.dart"], cwd=root, env=env,
                   check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return [json.loads(l) for l in open(out)]

def report(name, out, alert_mode=False):
    by = collections.defaultdict(lambda: [0, 0, 0, 0])
    for r, o in zip(rows, out):
        flagged = o["c"] in ("scam", "suspicious") if not alert_mode else bool(o.get("a"))
        b = by[r["src"]]
        if r["label"] == "scam": b[0] += 1; b[1] += flagged
        else: b[2] += 1; b[3] += flagged
    tot = [0, 0, 0, 0]
    print(f"== {name}" + (" (automatic alert popup)" if alert_mode else ""))
    for k, b in list(by.items()) + [("ALL", None)]:
        if b is None: b = tot
        else: tot = [a + c for a, c in zip(tot, b)]
        print(f"{k:10} scams flagged {b[1]:3}/{b[0]:3} = {100*b[1]/max(b[0],1):5.1f}%   genuine flagged {b[3]}/{b[2]}")
    if alert_mode: return
    json.dump([{**r, **o} for r, o in zip(rows, out)], open(f"{tmp}/{prefix}_{name}.json", "w", encoding="utf-8"), ensure_ascii=False)

report("server", server())
if "--no-phone" not in sys.argv:
    ph = phone()
    report("phone", ph)
    report("phone", ph, alert_mode=True)
