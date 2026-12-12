# Put the server online so the APK works for everyone

A server on your PC is only reachable on your own Wi-Fi. To have VirusTotal, Safe Browsing,
androguard, trends, feedback and the rest work on any phone, run `server/` on a public host.

## 1. Deploy on Render (free tier)

1. Rotate your API keys first (the old ones were exposed). Use only the new ones below.
2. render.com -> New -> Blueprint -> pick this GitHub repo. It reads `render.yaml`.
3. In the service's Environment tab, paste your keys:
   `VIRUSTOTAL_API_KEY`, `GOOGLE_SAFE_BROWSING_API_KEY`, `ABUSEIPDB_API_KEY`, and any of the
   free AI keys: `GROQ_API_KEY`, `NVIDIA_API_KEY`, `CEREBRAS_API_KEY`, `GEMINI_API_KEY`.
4. Wait for the deploy, then open `https://<name>.onrender.com/selftest` in a browser.
   Each integration shows `ok: true/false` and why. Fix any `false` before building the APK.
   Each AI provider has its own line (`ai_groq`, `ai_nvidia`, `ai_cerebras`, `ai_gemini`).

### Getting the free AI keys

All four are free and need no card. Set as many as you like: the server asks them in turn
(Groq, NVIDIA, Cerebras, Gemini), so when one is busy the next answers.

| Key | Where | Steps |
|---|---|---|
| `GROQ_API_KEY` | https://console.groq.com/keys | Sign in -> Create API Key -> copy (`gsk_...`). Also used for voice notes. |
| `NVIDIA_API_KEY` | https://build.nvidia.com | Sign in -> open any model (e.g. gpt-oss-120b) -> Get API Key -> copy (`nvapi-...`). |
| `CEREBRAS_API_KEY` | https://cloud.cerebras.ai | Sign in -> API Keys -> copy (`csk-...`). |
| `GEMINI_API_KEY` | https://aistudio.google.com/app/apikey | Create API key -> copy. Asked last: free-tier prompts may be used by Google. |

All three of the first services run OpenAI's open-weight model gpt-oss-120b. Groq's free tier
allows about 1,000 checks a day and 12 a minute (8,000 tokens a minute; one check is about 650).

How the server keeps within the free limits:
- **Only when unsure.** When the built-in rules already score a message 65+ (a clear scam), no
  AI is asked. `AI_MODE=always` asks every time; `AI_MODE=off` never does.
- **Cache.** The same scam text with different numbers is answered from memory for 24 hours.
  Nothing is written to disk, and digits are masked in cached explanations.
- **Chain.** A provider that says "too many requests" is rested and the next one is used, all
  within 7.5 seconds so the app (10 s timeout) never gives up first. If none answers, the
  built-in rules answer.

Free tier notes: the service sleeps after ~15 min idle, so the first request takes 30-60 s.
Accounts/audit use local SQLite and reset on redeploy.

Screenshots: the Docker image installs Tesseract, so image analysis reads the text in the
picture (English and Hindi) with no key. Voice notes are transcribed with Groq Whisper, so
they need `GROQ_API_KEY` (or a Gemini key; NVIDIA and Cerebras keys do not transcribe). With
neither, the server answers 503 and the app
says the note could not be analysed. It never reports a recording it could not hear as safe.

Google Safe Browsing: enable "Safe Browsing API" in the Google Cloud project that owns the key,
and allow it under the key's API restrictions.

## 2. Build the APK pointing at it

    flutter build apk --release --dart-define=SCAMSHIELD_BACKEND_URL=https://<name>.onrender.com

Install it. Profile -> Server address -> Test should show every service with a tick.
Users can still override the address there.

## Quick local alternative (demo only)

    cd server && ADMIN_API_KEY=<any-long-random-string> uvicorn main:app --host 0.0.0.0 --port 8000
    cloudflared tunnel --url http://localhost:8000     # prints a public https URL

## Optional: outside phone-number check

Set `IPQUALITYSCORE_API_KEY` (free tier at ipqualityscore.com) on the server to let "Check this number" ask
IPQualityScore for a fraud score, VoIP flag and recent-abuse flag. Only the 10 digits being checked are sent, never
anything about the person asking, and answers are cached for 24 hours. Leave it empty to turn it off; the app then
uses its own number rules and community reports. Coverage of Indian numbers has not been measured, so no accuracy
figure is claimed for it.
