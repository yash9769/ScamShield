# Nudge

A to-do list that rings like an alarm and lives on your home screen.

- **Timeline** of tasks grouped by Overdue / Today / Tomorrow / later.
- **Alarm-style reminders** via `AlarmManager.setAlarmClock` (exact, works in Doze). The notification has **Done** and **Snooze 10 min**. Swiping it away just dismisses it: the task stays on your list and widget.
- **Home screen widget** (Glance): next tasks, tap the circle to finish one, `+` to add.
- **Lock screen**: toggle "pin" in the app for a quiet always-there list on the lock screen. The widget is also declared `keyguard`-capable for devices that offer lock screen widgets.
- Alarms are restored after reboot, app update and clock/timezone change.

Build: open in Android Studio, or `./gradlew assembleDebug`. CI uploads the APK as an artifact.
