package com.salattracker.app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build

/**
 * Keeps exactly one pending AlarmManager alarm: the earliest of the next
 * alert and the next prayer boundary (used to refresh the widget and the
 * persistent "next prayer" notification). When it fires, [AlarmReceiver]
 * delivers what is due and calls [scheduleNext] again.
 */
object AlarmScheduler {
    const val ACTION_FIRE = "com.salattracker.app.FIRE"
    private const val REQ_FIRE = 4100
    const val STATUS_ID = 4200
    private const val STALE_ID = 4201

    const val CH_RING = "alarm_ring_v1"
    const val CH_STATUS = "status_v1"
    const val CH_INFO = "info_v1"

    private val SOUNDS = listOf("chime", "bells", "dawn", "alarm", "system", "silent")

    fun canExact(ctx: Context): Boolean {
        val am = ctx.getSystemService(AlarmManager::class.java)
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.S || am.canScheduleExactAlarms()
    }

    private fun firePending(ctx: Context): PendingIntent {
        val i = Intent(ctx, AlarmReceiver::class.java).setAction(ACTION_FIRE)
        return PendingIntent.getBroadcast(ctx, REQ_FIRE, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    fun openAppPending(ctx: Context, req: Int = 4300): PendingIntent {
        val i = Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(ctx, req, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    fun cancel(ctx: Context) {
        ctx.getSystemService(AlarmManager::class.java).cancel(firePending(ctx))
        ctx.getSystemService(NotificationManager::class.java).cancel(STATUS_ID)
    }

    fun scheduleNext(ctx: Context) {
        ensureChannels(ctx)
        val now = System.currentTimeMillis()
        val nextAlert = AlarmStore.events(ctx).firstOrNull { it.at > now && it.style != "off" }
        val nextTick = AlarmStore.days(ctx).flatMap { it.times }.map { it.at }.filter { it > now }.minOrNull()
        val target = listOfNotNull(nextAlert?.at, nextTick).minOrNull()
        val am = ctx.getSystemService(AlarmManager::class.java)
        val pi = firePending(ctx)
        am.cancel(pi)
        if (target != null) {
            try {
                val isAlert = nextAlert != null && nextAlert.at == target
                when {
                    isAlert && canExact(ctx) && AlarmStore.alarmClockMode(ctx) ->
                        am.setAlarmClock(AlarmManager.AlarmClockInfo(target, openAppPending(ctx)), pi)
                    canExact(ctx) -> am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, target, pi)
                    else -> am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, target, pi)
                }
            } catch (e: SecurityException) {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, target, pi)
            }
        }
        updateStatus(ctx)
        NextPrayerWidget.updateAll(ctx)
        checkStale(ctx, now)
    }

    // ---------------------------------------------------------------------
    // Channels
    // ---------------------------------------------------------------------

    fun soundUri(ctx: Context, sound: String, custom: String = ""): Uri? = when (sound) {
        "silent" -> null
        "system" -> RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
        "custom" -> if (custom.isNotEmpty()) Uri.parse(custom) else rawUri(ctx, "chime")
        else -> rawUri(ctx, sound)
    }

    private fun rawUri(ctx: Context, name: String): Uri {
        val id = when (name) {
            "bells" -> R.raw.bells
            "dawn" -> R.raw.dawn
            "alarm" -> R.raw.alarm
            else -> R.raw.chime
        }
        return Uri.parse("android.resource://${ctx.packageName}/$id")
    }

    private fun alertChannelId(sound: String, vibrate: Boolean) = "alert_${sound}_${if (vibrate) "v" else "s"}_v1"

    fun ensureChannels(ctx: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = ctx.getSystemService(NotificationManager::class.java)
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION_EVENT)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val labels = mapOf(
            "chime" to "Soft chime", "bells" to "Gentle bells", "dawn" to "Dawn melody",
            "alarm" to "Classic alarm", "system" to "System sound", "silent" to "Silent",
        )
        for (s in SOUNDS) for (v in listOf(true, false)) {
            val id = alertChannelId(s, v)
            if (nm.getNotificationChannel(id) != null) continue
            val ch = NotificationChannel(
                id,
                "Prayer alerts · ${labels[s]}${if (v) "" else " (no vibration)"}",
                if (s == "silent") NotificationManager.IMPORTANCE_DEFAULT else NotificationManager.IMPORTANCE_HIGH,
            )
            ch.description = "Prayer time notifications using the ${labels[s]} sound"
            ch.setSound(soundUri(ctx, s), if (s == "silent") null else attrs)
            ch.enableVibration(v)
            if (v) ch.vibrationPattern = longArrayOf(0, 400, 200, 400)
            ch.enableLights(true)
            ch.lightColor = Color.rgb(14, 165, 233)
            ch.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            nm.createNotificationChannel(ch)
        }
        if (nm.getNotificationChannel(CH_RING) == null) {
            val ch = NotificationChannel(CH_RING, "Ringing alarms", NotificationManager.IMPORTANCE_HIGH)
            ch.description = "Full-screen prayer alarms (sound is played by the alarm itself)"
            ch.setSound(null, null)
            ch.enableVibration(false)
            ch.setBypassDnd(true)
            ch.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            nm.createNotificationChannel(ch)
        }
        if (nm.getNotificationChannel(CH_STATUS) == null) {
            val ch = NotificationChannel(CH_STATUS, "Next prayer (persistent)", NotificationManager.IMPORTANCE_LOW)
            ch.description = "Always-visible countdown to the next prayer"
            ch.setShowBadge(false)
            nm.createNotificationChannel(ch)
        }
        if (nm.getNotificationChannel(CH_INFO) == null) {
            nm.createNotificationChannel(NotificationChannel(CH_INFO, "App information", NotificationManager.IMPORTANCE_DEFAULT))
        }
    }

    // ---------------------------------------------------------------------
    // Delivery
    // ---------------------------------------------------------------------

    fun deliver(ctx: Context, e: AlarmEvent) {
        ensureChannels(ctx)
        val needsService = e.style == "alarm" || (e.sound == "custom" && e.custom.isNotEmpty())
        if (needsService) {
            val i = Intent(ctx, AlarmService::class.java)
                .setAction(AlarmService.ACTION_RING)
                .putExtra("event", e.toJson().toString())
                .putExtra("once", e.style != "alarm")
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) ctx.startForegroundService(i) else ctx.startService(i)
                return
            } catch (ex: Exception) {
                // Background start not allowed (e.g. inexact alarm). Fall back to a loud notification.
            }
        }
        postNotification(ctx, e, if (needsService && e.sound == "custom") "alarm" else e.sound)
    }

    private fun postNotification(ctx: Context, e: AlarmEvent, sound: String) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        val b = builder(ctx, alertChannelId(sound, e.vibrate))
            .setSmallIcon(R.drawable.ic_stat_salat)
            .setContentTitle(e.title)
            .setContentText(e.body.lineSequence().firstOrNull() ?: "")
            .setStyle(Notification.BigTextStyle().bigText(e.body))
            .setContentIntent(openAppPending(ctx, 4400 + (e.id % 1000)))
            .setAutoCancel(true)
            .setCategory(Notification.CATEGORY_REMINDER)
            .setColor(Color.rgb(14, 165, 233))
            .setWhen(e.at)
            .setShowWhen(true)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) legacyAlert(b, soundUri(ctx, sound))
        try {
            nm.notify(e.id, b.build())
        } catch (ignored: SecurityException) {
        }
    }

    @Suppress("DEPRECATION")
    private fun legacyAlert(b: Notification.Builder, sound: Uri?) {
        b.setPriority(Notification.PRIORITY_HIGH)
        if (sound != null) b.setSound(sound)
    }

    @Suppress("DEPRECATION")
    fun builder(ctx: Context, channel: String): Notification.Builder {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(ctx, channel) else Notification.Builder(ctx)
    }

    // ---------------------------------------------------------------------
    // Persistent next-prayer notification
    // ---------------------------------------------------------------------

    data class Next(val name: String, val at: Long, val label: String, val hijri: String)

    fun nextPrayer(ctx: Context, now: Long = System.currentTimeMillis()): Next? {
        for (d in AlarmStore.days(ctx)) {
            val t = d.times.firstOrNull { it.fard && it.at > now } ?: continue
            return Next(t.name, t.at, t.label, d.hijri)
        }
        return null
    }

    private fun updateStatus(ctx: Context) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (!AlarmStore.persistent(ctx)) {
            nm.cancel(STATUS_ID)
            return
        }
        val n = nextPrayer(ctx) ?: run { nm.cancel(STATUS_ID); return }
        val b = builder(ctx, CH_STATUS)
            .setSmallIcon(R.drawable.ic_stat_salat)
            .setContentTitle("Next: ${n.name} · ${n.label}")
            .setContentText(listOf(AlarmStore.place(ctx), n.hijri).filter { it.isNotEmpty() }.joinToString(" · "))
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(true)
            .setWhen(n.at)
            .setUsesChronometer(true)
            .setContentIntent(openAppPending(ctx))
            .setColor(Color.rgb(14, 165, 233))
            .setCategory(Notification.CATEGORY_STATUS)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) b.setChronometerCountDown(true)
        try {
            nm.notify(STATUS_ID, b.build())
        } catch (ignored: SecurityException) {
        }
    }

    // ---------------------------------------------------------------------
    // Ask the user to open the app when the stored schedule runs low.
    // ---------------------------------------------------------------------

    private fun checkStale(ctx: Context, now: Long) {
        val lastDay = AlarmStore.days(ctx).lastOrNull()?.times?.lastOrNull()?.at ?: return
        if (lastDay - now > 3L * 24 * 3600_000) return
        if (now - AlarmStore.lastStaleWarning(ctx) < 20L * 3600_000) return
        AlarmStore.setStaleWarning(ctx, now)
        val b = builder(ctx, CH_INFO)
            .setSmallIcon(R.drawable.ic_stat_salat)
            .setContentTitle("Open Salat Tracker")
            .setContentText("Tap to refresh prayer times and keep your alarms running.")
            .setContentIntent(openAppPending(ctx))
            .setAutoCancel(true)
        try {
            ctx.getSystemService(NotificationManager::class.java).notify(STALE_ID, b.build())
        } catch (ignored: SecurityException) {
        }
    }

    fun refreshWidgetsOnly(ctx: Context) {
        val mgr = AppWidgetManager.getInstance(ctx)
        val ids = mgr.getAppWidgetIds(ComponentName(ctx, NextPrayerWidget::class.java))
        if (ids.isNotEmpty()) NextPrayerWidget.updateAll(ctx)
    }
}
