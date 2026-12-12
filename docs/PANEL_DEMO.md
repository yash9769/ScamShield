# Showing ScamShield to a panel from a laptop

The app is an Android app, so the panel cannot watch a phone from across a room.
The fix is to **mirror the phone onto the laptop** and show the laptop screen (or
a projector). The real app keeps running on the phone, so every feature works,
including voice notes, screenshots, the camera and automatic SMS checks.

A Windows or web version is not a good option: the `windows/` folder is only a
stub and the SMS, call, camera, biometric and Safe Vault features are Android only.

## Option 1 (recommended): scrcpy, the phone on the laptop screen

scrcpy is free and open source (github.com/Genymobile/scrcpy). It shows the phone
screen in a window, lets you tap with the mouse, and plays the phone's sound on the
laptop (Android 11 or newer).

1. **Phone:** Settings > About phone > tap *Build number* 7 times, then Settings >
   System > Developer options > turn on **USB debugging**. (On Xiaomi/Redmi also turn
   on *USB debugging (Security settings)* so the mouse can tap.)
2. **Laptop (Windows):** download the scrcpy `win64` zip from the GitHub releases
   page and unzip it. It already contains `adb`.
3. Plug the phone in with a USB cable and tap *Allow* on the phone.
4. Open a terminal in the scrcpy folder and run:

   ```
   scrcpy --window-title "ScamShield" --stay-awake
   ```

   Useful extras: `-f` full screen, `--record=demo.mp4` records everything (keep it
   as a backup video), `--turn-screen-off` keeps the phone dark while the laptop
   shows the app.
5. Connect the laptop to the projector or TV and make the scrcpy window full screen.

Wireless instead of a cable (same Wi-Fi): Developer options > *Wireless debugging* >
*Pair device with pairing code*, then `adb pair IP:PORT`, `adb connect IP:PORT`, then
`scrcpy`. A cable is more reliable in a hall.

## Option 2 (backup): Android emulator on the laptop

Android Studio > Device Manager > create a Pixel with Android 13 or newer, then drag
the APK into the emulator. Its **Extended controls (the "..." button) > Phone** tab
can send a fake SMS from any number, which is the easiest way to show automatic SMS
scam detection without a second phone. From a terminal: `adb emu sms send 5551234
"your text"`. The emulator also needs **Allow restricted settings** (see below).

## Before the panel (do this the day before)

- Install the newest APK, open it once, and wait for the server to wake. Open
  `https://<your-server>.onrender.com/health` in the phone browser; it can take a
  minute the first time. Keep the keep-alive pinger running so it never sleeps.
- **SMS auto-check:** Settings > Apps > ScamShield > the three dots > **Allow
  restricted settings**, then Permissions > SMS > Allow. Open ScamShield; Profile
  should say *On. Waiting for the next SMS.* Send the phone a scam-style SMS from
  another phone and keep ScamShield open (or recent) when it arrives.
- Put these on the phone: a scam screenshot (`QA/test-data/images/`), and a voice
  note you record yourself reading the script below.
- Turn on Do Not Disturb so no personal notification pops up on the big screen.
- Test the cable, the projector and the scrcpy window once in the real room.

## Demo script (about 5 minutes)

| Minute | Show | Say |
|---|---|---|
| 0:00 | Home screen | One screen for any message, link, QR, number, app or voice note. |
| 0:30 | Paste a scam SMS and tap Check | Verdict with reasons, in seconds, on the phone first. |
| 1:15 | Attach the scam screenshot | OCR reads the picture, then the same rules score it. |
| 2:00 | Attach the voice note | Voice scams: transcribed, then scored. |
| 2:45 | Check a phone number (+44 7911 123456) | Foreign numbers are never called safe. |
| 3:15 | Send the phone a scam SMS | Automatic check: an alert appears with no action by the user. |
| 3:45 | Simple Mode, then Read aloud | Built for older family members; six languages. |
| 4:30 | Results slide | Honest numbers: 82.8% English, 33.3% Hindi/Marathi, 0 false alarms. |

**Scam SMS to paste or send:**
`URGENT: Your SBI account is blocked. Update KYC now at http://sbi-kyc-update.xyz or lose access. Share the OTP with our agent.`

**Voice note script (read it slowly in your own voice):**
"This is the cyber crime branch. A parcel in your name has drugs in it. You are
under digital arrest. Do not tell anyone. Transfer two lakh rupees to this account
now, or we will arrest you in one hour."

## If something fails on stage

- Server asleep or no internet: the text check still works on the phone alone
  (offline rule engine). Say so, it is the main design point.
- scrcpy window blank: unplug and replug the cable, then run the command again.
- No time to fix anything: play the recorded `demo.mp4` or the demo video.
