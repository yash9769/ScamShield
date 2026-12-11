package com.nudge.app

import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.glance.appwidget.updateAll
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

object Notifier {
    const val CH_REMINDER = "reminders"
    const val CH_PINNED = "pinned"
    private const val PINNED_ID = 1

    fun createChannels(c: Context) {
        val nm = c.getSystemService(NotificationManager::class.java)
        val sound = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
        val reminders = NotificationChannel(CH_REMINDER, "Task reminders", NotificationManager.IMPORTANCE_HIGH).apply {
            description = "Rings like an alarm when a task is due"
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 300, 200, 300, 200, 600)
            setSound(
                sound,
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
            lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
        }
        val pinned = NotificationChannel(CH_PINNED, "Up next (lock screen)", NotificationManager.IMPORTANCE_LOW).apply {
            description = "A quiet list of your open tasks on the lock screen"
            lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
            setShowBadge(false)
        }
        nm.createNotificationChannels(listOf(reminders, pinned))
    }

    private fun actionPi(c: Context, action: String, id: Long): PendingIntent = PendingIntent.getBroadcast(
        c, id.toInt(),
        Intent(c, ActionReceiver::class.java).setAction(action).putExtra(EXTRA_ID, id),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    @SuppressLint("MissingPermission")
    fun showReminder(c: Context, t: Task) {
        val open = PendingIntent.getActivity(
            c, t.id.toInt(), Intent(c, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val n = NotificationCompat.Builder(c, CH_REMINDER)
            .setSmallIcon(R.drawable.ic_stat_nudge)
            .setContentTitle(t.title)
            .setContentText("Due " + Fmt.time(t.dueAt))
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setWhen(t.dueAt).setShowWhen(true)
            .setContentIntent(open)
            .setAutoCancel(true) // swipe it away: the task stays on your list and widget
            .addAction(0, "Done", actionPi(c, ACTION_DONE, t.id))
            .addAction(0, "Snooze 10 min", actionPi(c, ACTION_SNOOZE, t.id))
            .build()
        try {
            NotificationManagerCompat.from(c).notify(t.id.toInt(), n)
        } catch (_: SecurityException) {
        }
    }

    /** Quiet, always-there list on the lock screen (opt-in from the app). */
    @SuppressLint("MissingPermission")
    fun updatePinned(c: Context) {
        val nm = NotificationManagerCompat.from(c)
        val open = TaskStore.all(c).filter { !it.done }.sortedBy { it.dueAt }
        if (!TaskStore.isPinned(c) || open.isEmpty()) {
            nm.cancel(PINNED_ID)
            return
        }
        val now = System.currentTimeMillis()
        val style = NotificationCompat.InboxStyle()
        open.take(6).forEach { style.addLine(Fmt.short(it.dueAt, now) + "   " + it.title) }
        if (open.size > 6) style.setSummaryText("+${open.size - 6} more")
        val tap = PendingIntent.getActivity(
            c, 0, Intent(c, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val n = NotificationCompat.Builder(c, CH_PINNED)
            .setSmallIcon(R.drawable.ic_stat_nudge)
            .setContentTitle(open.first().title)
            .setContentText("Next · " + Fmt.short(open.first().dueAt, now) + " · ${open.size} open")
            .setStyle(style)
            .setOngoing(true).setOnlyAlertOnce(true).setSilent(true).setShowWhen(false)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setContentIntent(tap)
            .build()
        try {
            nm.notify(PINNED_ID, n)
        } catch (_: SecurityException) {
        }
    }
}

/** Refreshes every surface that shows tasks: home widget + lock screen list. */
object Surfaces {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    fun refresh(c: Context): Job {
        val app = c.applicationContext
        return scope.launch {
            Notifier.updatePinned(app)
            TaskWidget().updateAll(app)
        }
    }
}
