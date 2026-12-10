# Automatic SMS checking: when does it alert?

**Rule: a genuine message must never raise an alarm.** Every incoming SMS is still
checked and saved to History, but the popup and notification appear only when the
phone is sure.

## The policy (`lib/services/sms_alert_policy.dart`)

An alert needs all of these:

1. The **on-device rules** score the message **50 or more**. The server or AI saying
   "Scam" counts only if the on-device rules already score it 30 or more. The AI alone
   can no longer raise an alarm.
2. At least one **hard signal**: something genuine messages do not do (a fake web
   address, "reward to claim", "refund with a link", an upfront fee, a disconnection
   threat, a request to share a code, installing an app, a "digital arrest" threat...).
   Words like "bank", "account", "link", "urgent" or "OTP" are not enough.
3. A message from a **registered sender ID** (`VM-HDFCBK`, `JD-KOTAKD-S`) needs **two
   different** hard signals, because genuine bank alerts come from those senders.
4. The person has not tapped **Not a scam** on that kind of message. This is stored on
   the phone only (sender + message shape, numbers and links removed).

Anything that fails the test is saved to History as at most "Suspicious" (score
capped at 59), never as "Scam". A bank's own one-letter short link (`kotk.in` from
sender `KOTAKD`) is no longer called a look-alike; fake sub-domains such as
`hdfcbank.verify-login.top` are never excused.

## Measured (on-device rules, no AI, no server)

Reproduce with `tool/sms_eval/` (see `build_sets.py`). "Old" is the previous rule
(Scam, or Suspicious at 60+); "new" is the policy above.

| Set | Genuine | Falsely alerted old / new | Scams | Alerted old / new |
|---|---|---|---|---|
| UCI SMS Spam Collection (real, English) | 4,827 | 0 / 0 | 747 | 0 / 0 |
| India SMS set, de-duplicated (generated) | 4,809 | 0 / 0 | 777 | 195 / 403 |
| Our self-written Indian bank, UPI, OTP, delivery messages | 96 | 0 / 0 | 31 | 17 / 22 |
| Messages with sender IDs (incl. Kotak, HDFC, ICICI, SBI) | 9 | 1 / 0 | 4 | 3 / 4 |
| Held-out English | 30 | 0 / 0 | 29 | 12 / 17 |
| Held-out Hindi / Marathi / Hinglish | 8 | 0 / 0 | 12 | 2 / 2 |
| Dev set (200) | 100 | 0 / 0 | 100 | 20 / 24 |

**Honest limits**

- **No false alarms on about 9,900 genuine messages**, but none of the public sets is
  real Indian bank traffic. UCI is UK/Singapore chat, and the India set is generated
  from templates. The Kotak false alarm that started this work (`kotk.in`) was in none
  of them, so a clean score here does not prove no other genuine message is wrong.
- The self-written sets and the Kotak case were used while fixing the rules, so they
  are not a blind test.
- **It misses most scams** in the alerting sense: for example 403 of 777 on the India
  set, 17 of 29 held-out English, 2 of 12 Hindi/Marathi, and none of the UK
  premium-rate spam. That is the price of never alerting on a genuine message. Missed
  scams that score 30 to 59 are still saved to History as "Suspicious".
- Real messages need real tests. When a genuine message is flagged, tap **Not a scam**
  and send a screenshot, and it becomes a test case.
