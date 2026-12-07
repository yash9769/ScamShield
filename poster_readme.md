# 🛡️ ScamShield — Poster README

> **Paste it. Scan it. Know in seconds if it's a scam.**
> A free, privacy-first Android app (Flutter) with a FastAPI + AI backend that tells anyone, in their own language, whether a message, link, QR code, voice note, phone number or APK is safe, and what to do next.

Everything a poster, slide deck or demo script needs is on this page. Facts below are taken from the code in this repository (branch `V2-Final`); items that are built but not yet tested on a real phone are marked.

---

## 1. At a glance

| | |
|---|---|
| **Name** | ScamShield |
| **Tagline** | *Check before you click, pay, or share an OTP.* |
| **Platform** | Android app (Flutter; iOS/web scaffolding present) |
| **Backend** | FastAPI (Python 3.11) in Docker on Render (free tier) |
| **Live API** | https://scamshield-api-1ca3.onrender.com (`/health`) |
| **Latest APK** | https://github.com/yash9769/ScamShield/releases/download/v2.0.0-final/app-release.apk |
| **Source** | https://github.com/yash9769/ScamShield (branch `V2-Final`) |
| **Languages in the app** | English, हिन्दी, मराठी, বাংলা, தமிழ், తెలుగు |
| **Price** | Free; no ads; no account needed to scan |
| **India helpline built in** | Cybercrime helpline **1930** and cybercrime.gov.in |
| **Tests** | 404 Flutter tests + 319 server tests passing (CI on every push) |

---

## 2. The problem

- Scam texts, fake KYC/UPI links, "digital arrest" calls, fake courier fees, task-and-deposit job offers and malicious APKs reach ordinary people every day.
- The victims are often **older, non-technical, or not comfortable in English**, and they have **seconds** to decide while someone pressures them.
- Existing tools are either enterprise security suites, English-only, or send your private messages to a server.

## 3. Our solution

ScamShield gives a **plain-language verdict** — *Safe / Suspicious / Scam* — **with the reasons**, in the user's language, and tells them the **next safe step** (don't reply, don't pay, call 1930). It works **offline on the phone first** and asks the server and AI only when it needs a second opinion.

**Design rules we hold ourselves to**

1. **Never say "safe" when we don't know.** A number nobody has reported is "No reports found yet", not "safe".
2. **Explain, don't just score.** Every verdict lists the concrete reasons.
3. **Privacy by default.** Opt-in for anything that leaves the phone; messages are redacted before any report is sent.
4. **Works with a weak connection.** On-device rule engine is always available; server wake-ups are explained, not hidden.
5. **Built for people who struggle to read.** Simple Mode: one big button, big text, read-aloud, no jargon.

---

## 4. Features A to Z

### A
- **Account (optional).** Local PBKDF2-hashed account, optional Google sign-in and cloud account for Family and sync. Scanning needs no account.
- **AI verdicts (smart gating).** Free-tier AI chain (Groq → NVIDIA → Cerebras → Gemini) asked only when the rules are unsure; see §6.
- **APK scanner.** Upload an Android app file → permissions, embedded secrets, YARA signatures, VirusTotal, Google Safe Browsing, risk score and a shareable PDF report. Falls back to on-device analysis if the server is unreachable.
- **Auto-check incoming SMS** *(new)*. Opt-in toggle in Profile with a clear explanation and permission request; scores each new text on the phone. Runs while the app process is alive; texts that arrive while the app is closed are queued and checked on next open.

### B
- **Backup & restore.** Encrypted (AES-256-GCM, key from your passphrase via PBKDF2) export/import of scan history.
- **Breach check.** Email exposure lookup (XposedOrNot) and a global breach feed with offline fallback.
- **Biometric unlock** *(new)*. Fingerprint / face for the Safe Vault.

### C
- **Check this number** *(new)*. Type a caller/sender; get community reports, plus warnings for international numbers, toll-free, 140 telemarketing, short codes and sender names. Can report a number with a category. Never labels an unreported number "safe".
- **Clipboard check.** Offers to scan a copied link/message when the app opens.
- **Community reports & reputation.** Anonymous indicator reports (URL/phone) with a reputation lookup.
- **Crash & error reporter.** Failures after launch are reported (redacted) so we hear about them; new fingerprints can alert a webhook.
- **Cybercrime help.** Call 1930, open the national portal, build an evidence PDF.

### D
- **Digital-arrest detection.** Flags "you are under digital arrest / CBI / customs, stay on the video call" scripts.
- **DPDP privacy suite.** Consent screen, privacy settings, **My Data** (export), right-to-erasure, privacy policy, third-party processor list.

### E
- **Examples for every input.** Try-it samples for text, link, voice and QR, so a first-time user sees how it works in one tap.
- **Explainable results.** Each reason has a label, description and score contribution.

### F
- **Family protection.** Create/join a family group; a relative gets an alert when you scan something dangerous (verdict and summary only — never the message).
- **Feedback.** "Was this right?" on every result feeds accuracy tracking.

### G
- **Google Safe Browsing & VirusTotal** lookups for links and file hashes (server side; keys never in the app).

### H
- **History.** Searchable, filterable (All / Threats / Safe), swipe to delete, PDF complaint evidence.
- **Home-screen widget** with protection status.
- **How we check.** An in-app page showing exactly how a verdict is reached and tested.

### I
- **Image / screenshot scan** (server OCR path) and **share-to-ScamShield** from other apps.

### L
- **Language switch.** Six languages; changing language updates every open screen immediately.
- **Learn.** Cyber Threat Academy: spot-the-scam quiz, short modules, vigilance score and leaderboard.
- **Look-alike domain detection.** Catches `micrisoft.com`, `paypa1-secure.com`, `sbi.co.in.verify-login.top` without network or AI (same logic on phone and server).

### N
- **Notifications.** Local alerts and push registration for family alerts.

### O
- **OSINT lookups.** Hash, URL, IP and domain reputation endpoints.
- **Offline-first.** The on-device `ScamDetector` runs with no internet.

### P
- **Profile & settings.** Persisted switches (alerts, clipboard check, SMS auto-check, Simple Mode, language).

### Q
- **QR scanner.** Reads a QR code's content (URL, UPI payment, text) and checks it before you open or pay.

### R
- **Read aloud** *(new)*. Simple Mode results are spoken in the chosen language using the phone's own text-to-speech; tells the user if that language's voice isn't installed.
- **Report a wrong answer.** Reviewable, redacted report of a miss or false alarm → exported into new regression test cases.
- **Render keep-alive friendly.** `/health` endpoint and a "waking up our server" message on the free tier.

### S
- **Safe Vault with a bank-style lock** *(new)*. 4- or 6-digit PIN (weak PINs refused), optional fingerprint/face, escalating lockout, auto-lock on leaving the app and after 3 idle minutes, **PIN re-check before showing or copying a secret**, clipboard auto-clears, screenshots and recent-apps preview blocked (Android).
- **Scam Trends.** Live trends from the server plus built-in scam types that always show; handles waking/offline/empty states.
- **Simple Mode.** A whole app reduced to one big "Check" button with plain-language answers, localized, with a Language button.
- **SIM/device guard.** Device integrity (root / emulator hints) and OS settings shortcuts.

### U
- **UPI verify.** Parse and sanity-check UPI payment requests before paying.

### V
- **Voice-note scan.** Audio → transcription → same analysis.

### W
- **Warn my family** *(new)*. One tap on a flagged result opens the phone's share sheet with a ready message (WhatsApp, SMS…). Links are trimmed, emails/phone numbers/OTP-like codes are masked. The app sends nothing itself.

---

## 5. What's new in this release (v2.0.0-final)

| New | What it does |
|---|---|
| Auto-check incoming SMS | Opt-in background-style screening of new texts (while app is running) |
| Check this number | Community reports + number-pattern warnings |
| Warn my family | One-tap redacted alert via the share sheet |
| Read aloud | Spoken results in Simple Mode, per-language |
| Vault PIN + biometrics | Bank-style lock, lockout, auto-lock |
| Vault re-lock + screenshot block | PIN again before reveal/copy; FLAG_SECURE |
| Language everywhere | Switching language rebuilds all open screens; Simple Mode and Profile translated |
| Scam Trends rewrite | Always shows content; auto-retry |
| Report a wrong answer | Misses become new test cases |
| Crash/error reporter | Hear about failures after launch |
| Server warm-up message | "Waking up our server…" instead of a hang |
| 12 new scam patterns + 71-message corpus | Task/deposit jobs, "sent by mistake", `.apk` links, remote-access apps, fake rewards, investment/crypto doubling, family emergencies, account-locked links, refund links, GST/tax fees; one genuine-OTP false alarm fixed. Same rules on phone and server. |

---

## 6. Architecture

```
┌──────────────────────────── Android phone (Flutter) ────────────────────────────┐
│  Screens: Home · Scan · Simple Mode · Vault · Numbers · History · Learn · Family  │
│                                                                                  │
│  On-device engine (always works offline)                                         │
│   ScamDetector rules · look-alike domains · QR/UPI parser · number checker       │
│                                                                                  │
│  Local storage                                                                   │
│   SQLite (history, prefs) · secure storage (vault, PIN hash, keys)               │
│                                                                                  │
│  Native (Kotlin)  SMS receiver · call-screening bridge · widget · security chan. │
└───────────────┬──────────────────────────────────────────────────────────────────┘
                │ HTTPS (only what the user chooses to send; redacted reports)
                ▼
┌──────────────────────── FastAPI server (Docker on Render) ───────────────────────┐
│  /analyze /analyze-voice /analyze-image /scan /scan-batch                         │
│  /osint/* /reputation/* /report /feedback/* /client-errors /trends /breach        │
│  /account/* /family/* /sync/* /push/* /learning/*                                 │
│                                                                                  │
│  Rule engine (same rules as phone)  →  AI chain only when unsure                 │
│   Groq → NVIDIA → Cerebras → Gemini · in-memory cache · digits masked            │
│                                                                                  │
│  APK pipeline: Androguard · YARA rules · VirusTotal · Safe Browsing              │
│  Stores: SQLite (reports, feedback, errors, accounts)                            │
└───────────────┬──────────────────────────────────────────────────────────────────┘
                ▼
   VirusTotal · Google Safe Browsing · AbuseIPDB · XposedOrNot · AI providers
```

### How one message is checked

1. **On the phone:** the rule engine scores the text instantly (keywords, links, look-alike domains, OTP requests, threats, fees, impersonation, new patterns).
2. **Server (if online):** same rules plus link reputation. If the rules are already sure it's a scam (score ≥ 65), the AI is **not** asked.
3. **AI (only if unsure):** providers are tried in order; a busy provider is rested; a time budget stays under the app's 10-second timeout. Verdicts are cached with digits masked, in memory only.
4. **Result:** Safe / Suspicious / Scam + reasons + next steps; offer **Warn my family**, **Report a wrong answer**, **Read aloud**.
5. **If the server is asleep:** the app shows "Waking up our server…" and falls back to the on-device verdict.

---

## 7. Tech stack

| Layer | Technology |
|---|---|
| App | Flutter 3.44 / Dart 3.11, Material, custom dark theme |
| Local data | sqflite, shared_preferences, flutter_secure_storage |
| Security | local_auth (biometrics), PBKDF2-SHA256, AES-256-GCM (backups) |
| Device | mobile_scanner (QR), flutter_tts, share_plus, permission_handler, receive_sharing_intent, flutter_local_notifications, Firebase Messaging |
| Native | Kotlin: SMS BroadcastReceiver, call-screening service, home widget, security channel |
| Server | FastAPI, Uvicorn, SQLite, slowapi (rate limits) |
| Analysis | Androguard, YARA, httpx, lookalike detector |
| AI | Groq, NVIDIA, Cerebras, Google Gemini (free tiers, gated) |
| Intel | VirusTotal, Google Safe Browsing, AbuseIPDB, XposedOrNot |
| DevOps | Docker, Render blueprint (`render.yaml`), GitHub Actions (CI + APK build/release) |

---

## 8. Privacy & trust

- **Local first.** History, vault and PIN hash live on the phone (secure storage / SQLite).
- **Opt-in network features.** Reports and error reports show a review step and are redacted (links cut at `?`, emails/UPI ids, long numbers).
- **Family alerts** carry only verdict and summary, never the message.
- **API keys never ship in the app.** They live in Render environment variables; CI fails if a key appears in source.
- **DPDP-aligned.** Consent, data export, erasure, policy and processor list included.
- **Honest wording.** "No reports found" is never "safe".

---

## 9. Quality & testing

- **Flutter:** 404 tests (widgets at 320 px and 1.4× text, tap-every-control sweeps, vault/PIN/lockout, reporting, trends, language parity across all 6 languages, number checker, share/read-aloud).
- **Server:** 319 tests (APIs, privacy, AI provider chain, look-alikes, APK scan, reporting, heuristics).
- **Shared corpus:** 71 realistic Indian scam and genuine messages run through **both** the Dart and Python engines so they cannot drift. *(Authored by us from common scam patterns, not collected from victims.)*
- **CI:** analyze + tests + secret-leak gate on every push; APK built and attached to the release automatically.

---

## 10. Demo script (≈90 seconds)

1. Open the app → **Simple Mode** → one big button.
2. Paste *"Your SBI account is blocked. Update KYC at http://sbi-kyc-update.top or lose access"* → **Scam**, with reasons.
3. Tap **Read aloud** (switch language to Hindi first for effect).
4. Tap **Warn my family** → share sheet with the masked alert.
5. **Check this number** → enter a mobile number → "No reports found yet — that doesn't mean it's safe".
6. Open **Safe Vault** → PIN/fingerprint → show a secret needs the PIN again.
7. Scan a QR / UPI request; show **Scam Trends**.
8. Close: *"Free, private, in six languages — and 1930 is one tap away."*

---

## 11. Honest limitations (put these in Q&A, not on the poster)

- **Android only for now**; the SMS receiver, vault screenshot block, fingerprint prompt, read-aloud and call screening are built but **need real-device testing**; call screening is not yet switched on in the app.
- **SMS auto-check works while the app process is running** (queued otherwise). **WhatsApp/notification checking is not built** (needs special-access permission).
- **Free-tier server** sleeps after ~15 min idle (first request can take ~50 s); an external ping every ~10 min keeps it warm. Community reports are in an ephemeral database and reset on restart.
- **Rule engine is not perfect**; the AI helps but free-tier limits apply. Keep reporting wrong answers.
- **Vault PIN gates the screen**; notes remain stored in the phone's secure storage rather than being re-encrypted with the PIN.
- Some screens (History, Learn, Breach, vault dialogs) are still English only.

---

## 12. Roadmap

- Notification/WhatsApp message screening
- Call-screening role enabled with caller-ID reputation
- Persistent database for community reports
- More languages and full translation of every screen
- Play Store release with a proper signing key
- iOS build

---

## 13. Poster layout cheat-sheet

| Block | Content to use |
|---|---|
| **Title bar** | 🛡️ ScamShield — *Check before you click.* |
| **Problem** | §2 (no invented statistics; cite 1930 helpline if you add figures from an official source) |
| **Solution** | §3 + the three-step graphic: *Paste → Verdict + reasons → Next safe step* |
| **Screens** | Home · Scan result (Scam) · Simple Mode · Check number · Safe Vault · Trends |
| **Architecture** | §6 diagram |
| **Innovations** | Offline-first rules + gated AI chain · look-alike domains · Simple Mode with read-aloud · Warn my family · vault with PIN re-lock |
| **Impact / who it helps** | Elderly users, non-English speakers, first-time smartphone users, families |
| **Tech** | §7 table |
| **Results** | 404 + 319 tests, 71-message shared corpus, 6 languages |
| **QR codes** | APK release link and the GitHub repo |
| **Team / contact** | *(fill in names, college/organisation, email)* |

---

## 14. Quick start

```bash
# App
flutter pub get
flutter run --dart-define=SCAMSHIELD_BACKEND_URL=https://scamshield-api-1ca3.onrender.com

# Server
cd server
pip install -r requirements.txt
ADMIN_API_KEY=changeme uvicorn main:app --reload --port 8000
```

Environment variables for the server (set in Render, never in the app): `GROQ_API_KEY`, `NVIDIA_API_KEY`, `CEREBRAS_API_KEY`, `GEMINI_API_KEY`, `VIRUSTOTAL_API_KEY`, `GOOGLE_SAFE_BROWSING_API_KEY`, `ABUSEIPDB_API_KEY`, `ADMIN_API_KEY`, `AI_MODE` (`smart` | `always` | `off`), optional `ERROR_ALERT_WEBHOOK`.

---

*If money is lost to a scam in India: call **1930** immediately and report at **cybercrime.gov.in**.*
