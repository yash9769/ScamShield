package com.nudge.app

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationManagerCompat
import java.time.Instant
import java.time.ZoneId

const val ACTION_FIRE = "com.nudge.app.FIRE"
const val ACTION_DONE = "com.nudge.app.DONE"
const val ACTION_SNOOZE = "com.nudge.app.SNOOZE"
const val EXTRA_ID = "task_id"

/** Alarm-clock style scheduling: exact, survives Doze, needs no special permission. */
object Reminders {
    private fun firePi(c: Context, id: Long): PendingIntent = PendingIntent.getBroadcast(
        c, id.toInt(),
        Intent(c, AlarmReceiver::class.java).setAction(ACTION_FIRE).putExtra(EXTRA_ID, id),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    fun schedule(c: Context, t: Task) {
        if (t.done || t.dueAt <= System.currentTimeMillis()) return
        val am = c.getSystemService(AlarmManager::class.java)
        val show = PendingIntent.getActivity(
            c, 0, Intent(c, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        am.setAlarmClock(AlarmManager.AlarmClockInfo(t.dueAt, show), firePi(c, t.id))
    }

    fun cancel(c: Context, id: Long) {
        c.getSystemService(AlarmManager::class.java).cancel(firePi(c, id))
        NotificationManagerCompat.from(c).cancel(id.toInt())
    }

    fun rescheduleAll(c: Context) = TaskStore.all(c).forEach { schedule(c, it) }
}

/** All task mutations go through here so the alarm always matches the data. */
object TaskActions {
    fun add(c: Context, title: String, dueAt: Long, repeat: Boolean): Task {
        val t = Task(id = System.currentTimeMillis(), title = title, dueAt = dueAt, repeatDaily = repeat)
        TaskStore.upsert(c, t)
        Reminders.schedule(c, t)
        return t
    }

    fun update(c: Context, t: Task) {
        Reminders.cancel(c, t.id)
        TaskStore.upsert(c, t)
        Reminders.schedule(c, t)
    }

    fun complete(c: Context, id: Long) {
        val t = TaskStore.get(c, id) ?: return
        Reminders.cancel(c, id)
        val now = System.currentTimeMillis()
        if (t.repeatDaily) {
            var z = Instant.ofEpochMilli(t.dueAt).atZone(ZoneId.systemDefault())
            while (z.toInstant().toEpochMilli() <= now) z = z.plusDays(1)
            update(c, t.copy(dueAt = z.toInstant().toEpochMilli()))
        } else {
            TaskStore.upsert(c, t.copy(done = true, doneAt = now))
        }
    }

    fun reopen(c: Context, id: Long) {
        val t = TaskStore.get(c, id) ?: return
        update(c, t.copy(done = false, doneAt = 0L))
    }

    fun snooze(c: Context, id: Long, minutes: Int) {
        val t = TaskStore.get(c, id) ?: return
        update(c, t.copy(dueAt = System.currentTimeMillis() + minutes * 60_000L, done = false))
    }

    fun delete(c: Context, id: Long) {
        Reminders.cancel(c, id)
        TaskStore.remove(c, id)
    }

    fun clearDone(c: Context) = TaskStore.removeDone(c)
}
