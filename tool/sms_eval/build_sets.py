"""Builds the evaluation sets for the automatic SMS check and prints how to run it.

Downloads two public datasets (needs network access to archive.ics.uci.edu,
huggingface.co and its CDN host us.aws.cdn.hf.co; needs pyarrow and pandas):
  * UCI SMS Spam Collection (5,574 real English SMS, UK/Singapore, CC BY 4.0)
  * CloveAI/india-spam-sms on Hugging Face (20,010 Indian-style SMS, MIT). It is
    template-generated, so near-duplicates are collapsed (digits -> #), which
    leaves 5,586 distinct messages. Treat it as a stress test, not real traffic.
Plus the files under dataset/sms_eval/ and the repo's own sets.

Usage:  python3 tool/sms_eval/build_sets.py OUT_DIR
Then:   EVAL_IN=OUT_DIR/all.jsonl EVAL_OUT=OUT_DIR/out.jsonl \
            flutter test tool/sms_eval/eval_phone_test.dart
        python3 tool/sms_eval/score.py OUT_DIR/all.jsonl OUT_DIR/out.jsonl
"""
import csv, io, json, os, re, sys, urllib.request, zipfile

out = sys.argv[1]
os.makedirs(out, exist_ok=True)
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
rows = []

def get(url):
    return urllib.request.urlopen(url, timeout=120).read()

zf = zipfile.ZipFile(io.BytesIO(get("https://archive.ics.uci.edu/static/public/228/sms+spam+collection.zip")))
for line in zf.read("SMSSpamCollection").decode("utf-8", "ignore").splitlines():
    lab, _, t = line.partition("\t")
    rows.append({"text": t, "label": "scam" if lab == "spam" else "legit", "src": "uci"})

import pandas as pd
pq = os.path.join(out, "india.parquet")
open(pq, "wb").write(get("https://huggingface.co/datasets/CloveAI/india-spam-sms/resolve/main/data/train-00000-of-00001.parquet"))
df = pd.read_parquet(pq)
df["k"] = df.text.map(lambda t: re.sub(r"\d+", "#", t))
for t, l in zip(df.drop_duplicates("k").text, df.drop_duplicates("k").label):
    rows.append({"text": t, "label": "scam" if l == 1 else "legit", "src": "india"})

for fn, lab in (("legit_indian_selfwritten.txt", "legit"), ("scam_indian_selfwritten.txt", "scam")):
    for t in open(os.path.join(root, "dataset/sms_eval", fn), encoding="utf-8"):
        if t.strip():
            rows.append({"text": t.strip(), "label": lab, "src": "sw_in"})
rows += json.load(open(os.path.join(root, "dataset/sms_eval/sender_cases.json"), encoding="utf-8"))
held = json.load(open(os.path.join(root, "poster/eval/heldout.json"), encoding="utf-8"))
for k, lab in (("scam_en", "scam"), ("ham_en", "legit"), ("scam_indic", "scam"), ("ham_indic", "legit")):
    for t in held[k]:
        rows.append({"text": t, "label": lab, "src": "heldout_" + k.split("_")[1]})
for fn in ("scam", "safe"):
    for r in csv.DictReader(open(os.path.join(root, f"dataset/{fn}_messages.csv"), encoding="utf-8")):
        rows.append({"text": r["message"], "label": "scam" if r["label"] == "scam" else "legit", "src": "dataset200"})

with open(os.path.join(out, "all.jsonl"), "w", encoding="utf-8") as f:
    for r in rows:
        f.write(json.dumps(r, ensure_ascii=False) + "\n")
print(len(rows), "messages written to", os.path.join(out, "all.jsonl"))
