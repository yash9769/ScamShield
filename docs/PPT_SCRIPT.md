# Podium script: three speakers, about 5 minutes (limit 7, bell at 6)

Rules: introduce yourselves with the **Slot Number only**. No names, no college,
no guide, no college badge. Speak in the same language as the slides (English).
Do not read the references slide aloud.

Slide order: 1 Title, 2 Introduction, 3 Aims and Objectives, 4 Literature Review,
5 Methodology, 6 Results, 7 References.

---

## Speaker 1: Title, Introduction, Aims and Objectives (about 1 min 40 s)

**Slide 1 (10 s)**
"Good morning. We are Slot Number 5154, Engineering and Technology, UG level.
Our project is ScamShield: offline-first, explainable scam checking for Indian users."

**Slide 2, Introduction (50 s)**
"In 2025, Indians lost about twenty-two thousand five hundred crore rupees to cyber
fraud, across more than twenty-eight lakh complaints. That is the provisional figure
from Home Ministry data.
Why do people fall for it? They have only seconds to decide, under pressure. The
scripts keep changing: digital arrest, KYC updates, fake jobs. And many people are
more comfortable in Hindi or Marathi. ScamShield is a phone app. You paste or scan a
message, a link, a QR code, a number or a file. It tells you Safe, Suspicious or Scam,
gives the reasons in plain words, and shows a next safe step, such as calling 1930."

**Slide 3, Aims and Objectives (40 s)**
"Our aim is to help an ordinary Indian user decide in seconds whether something is a
scam, with reasons, even without internet. We set five objectives: a clear verdict with
reasons; working on the phone, offline first; using the server and AI only when the
rules are unsure; measuring honestly, including non-English messages; and always giving
a next safe step. On the right are the four things we measured. My colleague will take
you through the literature and the method."

---

## Speaker 2: Literature Review and Methodology (about 1 min 45 s)

**Slide 4, Literature Review (50 s)**
"Recent work points the same way. Agarwal and colleagues, in 2025, studied 'Hi Mum and Dad'
SMS scams, where the scammer chats with the victim instead of sending just a link. But that
data is from the UK and has no on-phone explained verdict. Chen and colleagues, also 2025,
surveyed how large language models write convincing phishing and how to defend against it,
but that is not offline or India-specific. Roy and Cau, in 2025, showed that explained
warnings help people spot phishing, but on web pages and email, not Indian-language SMS.
Reputation services like VirusTotal and Google Safe Browsing flag known bad links, but a
brand-new scam text may not be listed yet. So, to our knowledge, the gap is offline,
explained verdicts for India-specific scam scripts, evaluated openly, including in
Indian languages."

**Slide 5, Methodology (60 s)**
"We use three layers. Layer one is a set of rules that runs on the phone. It is instant
and works with no internet. If the server is reachable, layer two runs the same rules on
the server and adds link checks. Layer three is a chain of AI models. It runs only when
the score is below sixty-five. If the rules already say Scam, we skip the AI. That saves
free-tier quota and keeps the verdict fast. If the server is asleep, the phone verdict is
what you see. The output is always Safe, Suspicious or Scam, with reasons. And the app
never says Safe when it is unsure. Now my colleague will show the results."

---

## Speaker 3: Results, Limits and Conclusion (about 1 min 45 s)

**Slide 6, Results (100 s)**
"We added rules in English, Hindi, Marathi and Hinglish. Then we wrote eighty new scams,
twenty per language, after the rules were done, and scored them once.
The rules flagged seventy-six percent of them; before, it was forty-one percent.
English reached eighty-five percent, Hindi seventy, Marathi sixty-five, Hinglish eighty-five.
Over three unseen sets, three hundred scams, recall went from thirty to seventy-three percent.
We want to be honest about the limits. About a quarter of unseen scams are still missed,
and on the first pass some genuine messages were flagged, which we then fixed. The automatic
popups are stricter: zero false popups on over ten thousand genuine messages, including nine thousand six hundred public ones,
but only about half of scams trigger one. The sets are self-written, we used rules only,
and we tested on one physical phone with no user study yet.
In conclusion, ScamShield gives instant, explained verdicts on the phone, and 1930 is one
tap away. Next, we will test on real, consented messages and run a user study.
Thank you. We are happy to take your questions."

**Slide 7**: leave it on screen during questions. Do not read it.

---

## Timing

| Speaker | Slides | Time |
|---|---|---|
| 1 | 1, 2, 3 | about 1:40 |
| 2 | 4, 5 | about 1:45 |
| 3 | 6 | about 1:45 |
| Total | | about 5:10 |

That leaves about a minute of slack. Use it for a 30-second live demo only if the
phone mirror is working: paste the scam SMS, show the verdict, and tap Simple Mode.
Practise with a stopwatch once. Rehearse the hand-offs: "my colleague will..."

## Likely panel questions (keep the answers short and honest)

- **Where did the data come from?** We wrote it ourselves, modelled on documented Indian
  scam patterns. It is not a public benchmark, so we call the numbers indicative.
- **Why is Hindi and Marathi so low?** Rules started English-only. We added Hindi and Marathi rules; they still
  trail English (65-70% against 85%).
- **Is the 73% reliable?** It is 300 self-written scams scored on the first pass, backed by 777 public Indian-style scams (54% to 74%), so treat it as an indication, not a
  benchmark. Real scams will differ.
- **Does it work offline?** Text checks do. Image, voice and APK scans need the server.
- **Why not just use AI for everything?** Rules are instant, free and private. AI is used
  only when the rules are unsure.
