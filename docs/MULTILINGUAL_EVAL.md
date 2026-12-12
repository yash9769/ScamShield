# Multilingual scam rules: what changed and how it was tested

## What changed
The old rule engine only knew English words, so a Hindi or Marathi scam message scored
close to zero. Both engines (server `server/main.py`, phone `lib/services/scam_detector.dart`)
now also apply a shared **multilingual lexicon**:

* `tool/gen_lexicon.py` is the one source. It writes `server/scam_lexicon.json` and
  `lib/services/scam_lexicon.dart`, so phone and server apply identical rules.
* It has 63 *concepts* (word lists in English, Devanagari Hindi, Devanagari Marathi and
  Hinglish spellings: "account", "block", "OTP", "fee", "lottery", "arrest", "family"...)
  and 38 *rules* that fire when the right concepts appear together (for example
  account + block + KYC/link/urgent, prize + fee, loan approved + fee, "family" + emergency + send money).
* It also has *caps* that hold a message at "safe" when it is a delivered OTP with the usual
  "do not share" line, a fraud-awareness notice, a maintenance notice, a plain transaction alert,
  a "not you? call" notice, or a reminder that points to the official app.
* A shared "suspicious web address" rule (hyphenated brand-like names, `.top/.cc/.xyz/.live`...).
* The automatic SMS popup policy (`sms_alert_policy.dart`) is unchanged in principle (score ≥ 50 and a
  "hard signal"); the new rule labels were added to its hard-signal list.

## Test sets (`dataset/eval_v2/`, 1,159 hand-written messages)
Written by the team (not real victim messages). 578 scam, 581 genuine, in English, Hindi, Marathi and Hinglish.

| Set | Scam / genuine | Role |
|---|---|---|
| `heldout` | 165 / 169 | Written first, scored once on the old rules. The new rules were written afterwards **with these messages in view**, so it is no longer independent. |
| `dev` | 113 / 108 | Used while writing the rules (tuning set). |
| `blind` | 120 / 124 | Written after the rules; scored once ("first pass") and then used to fix gaps. |
| `final` | 100 / 100 | Same: first-pass score, then used to fix gaps. |
| `fresh` | 80 / 80 | Written last. First-pass score below; afterwards only genuine-message false alarms were fixed. |

Run: `python3 tool/sms_eval/eval_v2.py <set>` (server + phone + popup). Tests:
`server/test_multilingual_sets.py`, `test/multilingual_sets_test.dart`.

## Results: scams flagged (Suspicious or Scam)

**First pass on sets the rules had not seen (blind + final + fresh = 300 scams, 304 genuine):**

| Engine | Scams flagged | Genuine flagged |
|---|---|---|
| Old rules (server) | 91 / 300 = 30.3 % | 8 / 304 = 2.6 % |
| New rules, server | 218 / 300 = 72.7 % | 12 / 304 = 3.9 % |
| New rules, phone | 214 / 300 = 71.3 % | 12 / 304 = 3.9 % |

Per language on the `fresh` set (20 scams each, first pass): old → new (server)
English 65 → 85 %, Hindi 25 → 70 %, Marathi 25 → 65 %, Hinglish 50 → 85 %.
First-pass false alarms were mostly "bank words only" messages, a plan-expiry reminder, and a PAN-Aadhaar
"linked" confirmation; those were fixed afterwards in the rules (caps, narrower link/expiry words).

**After tuning (all five sets, server rules):** dev 95.6 %, heldout 99.4 %, blind 97.5 %, final 94.0 %,
fresh 76.2 %; genuine flagged 0 / 108, 0 / 169, 0 / 124, 0 / 100, 1 / 80. These are *not* independent
estimates (the sets were used to tune), they show the rules do not regress.

**Automatic SMS popups** (stricter than "flagged"): scams that would pop up: dev 76 %, heldout 61 %,
blind 58 %, final 50 %, fresh 56 %. **False popups: 0** on every genuine message in these sets and on about
9,900 genuine public/self-written messages (UCI SMS Spam Collection 4,827, a de-duplicated Indian-style set 4,809,
96 self-written, 9 sender cases, 100 repo set). The Indian-style set (template-generated, not real traffic)
popups 571 of 777 scams (was 211 with the old rules).

## Large public benchmark (11,160 messages, old rules vs new rules, phone engine)
Run with `tool/sms_eval/build_sets.py` and `eval_phone_test.dart`; "old" is commit `0582a49` (before the shared
lexicon). Flagged = Suspicious or Scam. These sets were not written by us, but the Indian-style set is
template-generated and was looked at while removing false alerts, so treat its numbers as a stress test.

| Set | Genuine | Genuine flagged old → new | Scam | Scams flagged old → new | Popups (scams) old → new |
|---|---|---|---|---|---|
| UCI SMS Spam (UK/SG, English) | 4,827 | 0 → 4 | 747 | 47 → 124 (6.3% → 16.6%) | 0 → 74 |
| Indian-style SMS | 4,809 | 2 → 2 | 777 | 418 → 574 (53.8% → 73.9%) | 403 → 572 |
| Total | 9,636 | 2 → 6 (0.06%) | 1,524 | 465 → 698 (30.5% → 45.8%) | 403 → 646 |

False popups on all 9,636 genuine public messages: 0 (old and new). UCI spam is mostly UK premium-rate and
prize promotions, which the app is not built for, so its low recall is expected; the Indian-style scams are the
relevant figure.

## Honest limits
* All test messages were written by us; recall on real scams will differ, and a scammer who reads this file
  can phrase around the rules. These are rules, not a learned model.
* About a quarter to a third of scams still miss on a never-seen set, mostly short messages with no link,
  amount or known phrase. The popup policy deliberately misses more, to avoid false popups.
* Hindi and Marathi spellings vary a lot; the stem lists will need regular additions.
* Phone and server agree except for a few messages (regex differences), e.g. dev 106 vs 108 flagged.
* The `heldout` set no longer measures generalisation; use the first-pass numbers above.
