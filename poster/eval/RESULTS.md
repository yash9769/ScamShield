# Held-out evaluation (frozen: no rule was changed after these were run)

Messages in `heldout.json` were written by the team after the rules were
finished and were **not used to tune them**. They are still self-authored
(not real victim messages), so treat the numbers as indicative, not as a
benchmark. Run date: 2026-12-07, rule engine only (no AI).

| Set | Engine | Scams flagged (Suspicious or Scam) | Genuine falsely flagged |
|---|---|---|---|
| English (29 scam / 30 genuine) | Server rules (Python) | 24 / 29 = 82.8 % | 0 / 30 |
| English (29 scam / 30 genuine) | Phone rules (Dart) | 22 / 29 = 75.9 % | 0 / 30 |
| Hindi / Marathi / Hinglish (12 scam / 8 genuine) | Server rules | 4 / 12 = 33.3 % | 0 / 8 |
| Hindi / Marathi / Hinglish (12 scam / 8 genuine) | Phone rules | 4 / 12 = 33.3 % | 0 / 8 |

Rule engine speed (server, this machine): about 0.5 ms per message.

Development set (71 messages used while writing the rules):
before the new patterns the phone missed 14 of 41 scams and the server 12 of 41;
after, both miss 0 (this set was used for tuning, so it is not evidence of accuracy).

Findings: precision was 100 % on every set (no genuine message flagged);
recall is the weakness, especially outside English; phone and server rules
still differ on 2 held-out English messages.
