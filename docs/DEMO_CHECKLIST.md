# Demo checklist

What to do before presenting, what needs real keys or a real phone, and how to re-run the
automated checks. The app talks to `server/` (not `backend/`, which the app rejects).

## The day before

1. **Deploy `server/`** (see `DEPLOY_SERVER.md`) and set the keys you want to show:
   `GROQ_API_KEY` for AI verdicts and voice notes (add `NVIDIA_API_KEY` / `CEREBRAS_API_KEY` as
   backups when Groq is busy; see DEPLOY_SERVER.md for where to get each), `VIRUSTOTAL_API_KEY`,
   `GOOGLE_SAFE_BROWSING_API_KEY`, `ABUSEIPDB_API_KEY`.
2. Open `https://<name>.onrender.com/selftest`. Every integration you plan to show must say
   `"ok": true`. A `false` has its reason next to it.
3. **Build the APK with the server address baked in** (the build refuses to start without it):
   `flutter build apk --release --dart-define=SCAMSHIELD_BACKEND_URL=https://<name>.onrender.com`
4. Install it on the phone you will present on. Profile -> Server address -> Test: every
   service you rely on should show a tick.
5. **Sign in with email and password, not Google.** The Google button only appears when the
   APK is built with `--dart-define=GOOGLE_SERVER_CLIENT_ID=...` and the OAuth client lists the
   APK's SHA-1. The CI build passes neither and signs with a throwaway key, so the button is
   hidden there. That is expected, not a fault.
6. **Create the demo account now.** Accounts live in the server's SQLite file and are wiped on
   every Render redeploy, so never redeploy after this step.
7. Walk through every flow below once on that phone.

## 10 minutes before

- Open `https://<name>.onrender.com/health` in the phone's browser. The free tier sleeps after
  ~15 minutes and takes 30-60 s to wake, which looks like a hang on stage.
- Turn off battery saver and Do Not Disturb. Allow camera, notifications and storage when asked.
- Have the sample inputs below ready to paste.

## Flows to rehearse

| Feature | Try this | Needs |
|---|---|---|
| Text scan, scam | `URGENT: Your SBI account is blocked. Share OTP 482913 with our agent immediately or your account will be closed.` | Works with no key: the rules are sure, so no AI is asked (`AI_MODE=always` to force it) |
| Text scan, subtle scam | `Hi Ma, my phone fell in water. This is my new number, please send 5000 on GPay urgently, will explain` | An AI key: the rules alone are unsure about this kind |
| Text scan, safe | `Hey, are we still on for lunch tomorrow at 1?` | none |
| Link in a message | add `http://sbi-kyc-update.xyz` to the scam text | Safe Browsing / VirusTotal keys for live verdicts |
| Screenshot scan | Image tab -> Gallery, pick a screenshot of a scam SMS | Tesseract (already in the server image) |
| Voice note scan | Voice tab -> attach a recorded scam call | `GROQ_API_KEY` or `GEMINI_API_KEY` |
| APK scan | Check tab -> More ways to check -> App (APK), pick an `.apk`. For a red "Do not install" verdict use an app that reads SMS or has an accessibility service; a plain app shows green | androguard and YARA are in the server image; VirusTotal key for the cloud verdict, a working Safe Browsing key for its web addresses |
| QR / UPI | Scan QR with a UPI code | camera permission, real phone |
| Email breach check | Email leak -> enter an address | server must reach the breach database |
| Report + reputation | Report a number, then check it again | none |
| Learn, quiz, leaderboard | Learn tab; sign in for the leaderboard | account |
| Family alerts | Family -> create a group on one phone, join on another | two phones, account, push optional |
| History / vault / backup | History, Safe Vault, Backup | none |

## If something goes wrong on stage

- **An APK scan says "This file is not an Android app"**: the file is damaged or only renamed to
  `.apk`. Pick a real app file.
- **"Analysis Unavailable"** means the phone could not reach the server. Check the address in
  Profile -> Server address, and that the server has woken up.
- **Voice or image says it could not be analysed**: the message now gives the server's reason.
  "No readable text was found in this image" means pick a screenshot with visible text;
  "Voice transcription is not available" means the server has no `GROQ_API_KEY` or
  `GEMINI_API_KEY`; "took too long" usually means the free server was asleep, so try again.
  Only "check Profile > Server address" means the phone could not reach the server at all.
  It never reports a verdict it did not earn.
- The text scan has an on-device fallback, so it still gives an answer with no network.

## Checks that are already automated

Run from the repository root.

    # Server (no keys or network needed)
    cd server && pip install -r requirements.txt && sudo apt-get install -y tesseract-ocr
    python -m pytest test_server.py test_dpdp_privacy.py test_domain_intel.py test_media_and_routes.py test_accounts.py test_heuristic.py test_ai_providers.py -q

    # Server over real HTTP: dashboard login, audit-log redaction, every endpoint.
    # The rate-limit test floods /analyze on purpose, so it runs last.
    ADMIN_API_KEY=scamshield_admin_sec_key_2026 SESSION_SECRET_KEY=y python -m uvicorn main:app --port 8000 &
    python -m pytest test_adversarial_qa.py test_all_endpoints.py test_security_remediation.py -q

    # test_models.py calls Gemini for real and needs GEMINI_API_KEY; it is not run in CI.

    # App: analysis, unit tests, every screen at three phone sizes, and a tap on
    # every control of every screen
    flutter analyze
    flutter test

    # App against a running server: the app's real networking code versus the real API,
    # and the Scan screen end to end with a live verdict
    cd server && ADMIN_API_KEY=x SESSION_SECRET_KEY=y python -m uvicorn main:app --port 8000 &
    SCAMSHIELD_LIVE_URL=http://127.0.0.1:8000 flutter test test/live_server_contract_test.dart test/live_scan_flow_test.dart

## Not covered by any automated check

These need a real phone, so rehearse them: camera QR scanning, the system file and image
pickers, Google sign-in, push notifications, the home-screen widget, share-to-scan (share a
message or screenshot into ScamShield from another app), and behaviour on a slow or
captive-portal network.

**Not in this build, do not promise them:** real-time SMS screening and scam call
screening. They were removed from the app (commit f2369ba); the README's older sections on
them describe code that nothing in the app reaches. Also not run here:
live calls to Groq, Gemini, VirusTotal, Safe Browsing, AbuseIPDB and the breach database,
because no keys were available. Their request code is unchanged apart from the breach email
encoding and the voice transcription call, so `/selftest` after deploy is the check for them.
