package com.nudge.app

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

data class Task(
    val id: Long,
    val title: String,
    val dueAt: Long,
    val done: Boolean = false,
    val repeatDaily: Boolean = false,
    val doneAt: Long = 0L,
)

/** Tiny JSON-in-SharedPreferences store, shared by the app, widget and receivers. */
object TaskStore {
    private const val PREFS = "nudge"
    private const val KEY = "tasks"
    private const val KEY_PINNED = "pinned"

    private fun prefs(c: Context) =
        c.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    @Synchronized
    fun all(c: Context): List<Task> {
        val raw = prefs(c).getString(KEY, null) ?: return emptyList()
        return try {
            val arr = JSONArray(raw)
            (0 until arr.length()).map {
                val o = arr.getJSONObject(it)
                Task(
                    id = o.getLong("id"),
                    title = o.getString("title"),
                    dueAt = o.getLong("dueAt"),
                    done = o.optBoolean("done"),
                    repeatDaily = o.optBoolean("repeat"),
                    doneAt = o.optLong("doneAt"),
                )
            }
        } catch (e: Exception) {
            emptyList()
        }
    }

    @Synchronized
    private fun save(c: Context, list: List<Task>) {
        val arr = JSONArray()
        list.forEach {
            arr.put(
                JSONObject()
                    .put("id", it.id).put("title", it.title).put("dueAt", it.dueAt)
                    .put("done", it.done).put("repeat", it.repeatDaily).put("doneAt", it.doneAt)
            )
        }
        prefs(c).edit().putString(KEY, arr.toString()).apply()
    }

    fun get(c: Context, id: Long): Task? = all(c).firstOrNull { it.id == id }

    @Synchronized
    fun upsert(c: Context, t: Task) {
        val list = all(c).toMutableList()
        val i = list.indexOfFirst { it.id == t.id }
        if (i >= 0) list[i] = t else list.add(t)
        save(c, list)
    }

    @Synchronized
    fun remove(c: Context, id: Long) = save(c, all(c).filter { it.id != id })

    @Synchronized
    fun removeDone(c: Context) = save(c, all(c).filter { !it.done })

    fun isPinned(c: Context) = prefs(c).getBoolean(KEY_PINNED, false)
    fun setPinned(c: Context, v: Boolean) = prefs(c).edit().putBoolean(KEY_PINNED, v).apply()
}

object Fmt {
    private val zone: ZoneId get() = ZoneId.systemDefault()
    private val timeF get() = DateTimeFormatter.ofPattern("h:mm a", Locale.getDefault())
    private val dayF get() = DateTimeFormatter.ofPattern("EEE, d MMM", Locale.getDefault())
    private val shortF get() = DateTimeFormatter.ofPattern("EEE h:mm a", Locale.getDefault())

    fun time(ms: Long): String = timeF.format(Instant.ofEpochMilli(ms).atZone(zone))

    fun day(ms: Long, now: Long): String {
        val d = Instant.ofEpochMilli(ms).atZone(zone).toLocalDate()
        val today = Instant.ofEpochMilli(now).atZone(zone).toLocalDate()
        return when (d) {
            today -> "Today"
            today.plusDays(1) -> "Tomorrow"
            else -> dayF.format(d)
        }
    }

    /** "5:30 PM" for today, "Tue 9:00 AM" otherwise. */
    fun short(ms: Long, now: Long): String {
        val d = Instant.ofEpochMilli(ms).atZone(zone)
        val today = Instant.ofEpochMilli(now).atZone(zone).toLocalDate()
        return if (d.toLocalDate() == today) timeF.format(d) else shortF.format(d)
    }

    fun late(ms: Long, now: Long): String {
        val mins = ((now - ms) / 60_000).coerceAtLeast(0)
        return when {
            mins < 60 -> "${mins}m late"
            mins < 60 * 24 -> "${mins / 60}h late"
            else -> "${mins / (60 * 24)}d late"
        }
    }
}
