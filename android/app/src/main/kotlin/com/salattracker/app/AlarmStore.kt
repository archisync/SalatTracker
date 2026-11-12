package com.salattracker.app

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/** One alert computed by the Dart side (see lib/services/alarm_planner.dart). */
data class AlarmEvent(
    val id: Int,
    val at: Long,
    val key: String,
    val title: String,
    val body: String,
    val style: String,
    val sound: String,
    val custom: String,
    val vibrate: Boolean,
    val heading: String,
    val time: String,
) {
    fun toJson(): JSONObject = JSONObject()
        .put("id", id).put("at", at).put("key", key).put("title", title).put("body", body)
        .put("style", style).put("sound", sound).put("custom", custom).put("vibrate", vibrate)
        .put("heading", heading).put("time", time)

    companion object {
        fun fromJson(o: JSONObject) = AlarmEvent(
            id = o.optInt("id"),
            at = o.optLong("at"),
            key = o.optString("key"),
            title = o.optString("title"),
            body = o.optString("body"),
            style = o.optString("style", "notification"),
            sound = o.optString("sound", "chime"),
            custom = o.optString("custom", ""),
            vibrate = o.optBoolean("vibrate", true),
            heading = o.optString("heading"),
            time = o.optString("time"),
        )
    }
}

data class PrayerTime(val name: String, val at: Long, val label: String, val fard: Boolean)
data class DayTimes(val date: String, val hijri: String, val times: List<PrayerTime>)

/** Persists the schedule so alarms survive reboots and app death. */
object AlarmStore {
    private const val PREFS = "salat_native"

    private fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun savePayload(ctx: Context, payload: JSONObject) {
        prefs(ctx).edit().putString("payload", payload.toString()).apply()
    }

    fun clear(ctx: Context) {
        prefs(ctx).edit().remove("payload").remove("snoozed").apply()
    }

    private fun payload(ctx: Context): JSONObject? = try {
        prefs(ctx).getString("payload", null)?.let { JSONObject(it) }
    } catch (e: Exception) {
        null
    }

    fun events(ctx: Context): List<AlarmEvent> {
        val out = ArrayList<AlarmEvent>()
        payload(ctx)?.optJSONArray("events")?.let { arr ->
            for (i in 0 until arr.length()) arr.optJSONObject(i)?.let { out.add(AlarmEvent.fromJson(it)) }
        }
        out.addAll(snoozed(ctx))
        out.sortBy { it.at }
        return out
    }

    fun days(ctx: Context): List<DayTimes> {
        val out = ArrayList<DayTimes>()
        val arr = payload(ctx)?.optJSONArray("days") ?: return out
        for (i in 0 until arr.length()) {
            val d = arr.optJSONObject(i) ?: continue
            val ts = d.optJSONArray("times") ?: JSONArray()
            val times = ArrayList<PrayerTime>()
            for (j in 0 until ts.length()) {
                val t = ts.optJSONObject(j) ?: continue
                times.add(PrayerTime(t.optString("name"), t.optLong("at"), t.optString("label"), t.optBoolean("fard")))
            }
            out.add(DayTimes(d.optString("date"), d.optString("hijri"), times))
        }
        return out
    }

    fun place(ctx: Context): String = payload(ctx)?.optString("place", "") ?: ""

    private fun config(ctx: Context): JSONObject = payload(ctx)?.optJSONObject("config") ?: JSONObject()
    fun snoozeMinutes(ctx: Context) = config(ctx).optInt("snooze", 5).coerceIn(1, 60)
    fun durationMinutes(ctx: Context) = config(ctx).optInt("duration", 3).coerceIn(1, 30)
    fun persistent(ctx: Context) = config(ctx).optBoolean("persistent", false)
    fun alarmClockMode(ctx: Context) = config(ctx).optBoolean("alarmClock", true)
    fun fadeIn(ctx: Context) = config(ctx).optBoolean("fadeIn", false)

    // --- Snoozed alarms ----------------------------------------------------

    private fun snoozed(ctx: Context): List<AlarmEvent> {
        val out = ArrayList<AlarmEvent>()
        val raw = prefs(ctx).getString("snoozed", null) ?: return out
        try {
            val arr = JSONArray(raw)
            val now = System.currentTimeMillis()
            for (i in 0 until arr.length()) {
                val e = AlarmEvent.fromJson(arr.getJSONObject(i))
                if (e.at > now - 5 * 60_000) out.add(e)
            }
        } catch (ignored: Exception) {
        }
        return out
    }

    fun addSnooze(ctx: Context, e: AlarmEvent) {
        val list = snoozed(ctx).toMutableList()
        list.add(e)
        val arr = JSONArray()
        list.forEach { arr.put(it.toJson()) }
        prefs(ctx).edit().putString("snoozed", arr.toString()).apply()
    }

    // --- Delivered-event bookkeeping (prevents duplicates) ----------------

    fun wasDelivered(ctx: Context, e: AlarmEvent): Boolean =
        prefs(ctx).getStringSet("delivered", emptySet())!!.contains("${e.id}@${e.at}")

    fun markDelivered(ctx: Context, e: AlarmEvent) {
        val now = System.currentTimeMillis()
        val set = prefs(ctx).getStringSet("delivered", emptySet())!!
            .filter { s -> (s.substringAfter('@').toLongOrNull() ?: 0L) > now - 24 * 3600_000L }
            .toMutableSet()
        set.add("${e.id}@${e.at}")
        prefs(ctx).edit().putStringSet("delivered", set).apply()
    }

    fun lastStaleWarning(ctx: Context) = prefs(ctx).getLong("stale_warn", 0L)
    fun setStaleWarning(ctx: Context, t: Long) = prefs(ctx).edit().putLong("stale_warn", t).apply()
}
