package com.nudge.app

import android.app.Application
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class NudgeApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        Notifier.createChannels(this)
    }
}

class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        val t = TaskStore.get(c, i.getLongExtra(EXTRA_ID, -1L)) ?: return
        if (t.done) return
        Notifier.showReminder(c, t)
        val pr = goAsync()
        Surfaces.refresh(c).invokeOnCompletion { pr.finish() }
    }
}

class ActionReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        val id = i.getLongExtra(EXTRA_ID, -1L)
        if (id < 0) return
        when (i.action) {
            ACTION_DONE -> TaskActions.complete(c, id)
            ACTION_SNOOZE -> TaskActions.snooze(c, id, 10)
        }
        val pr = goAsync()
        Surfaces.refresh(c).invokeOnCompletion { pr.finish() }
    }
}

/** Alarms are wiped on reboot / app update / clock change: put them back. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        Reminders.rescheduleAll(c)
        val pr = goAsync()
        Surfaces.refresh(c).invokeOnCompletion { pr.finish() }
    }
}
