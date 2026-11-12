package com.salattracker.app

import android.app.Notification
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import org.json.JSONObject

/**
 * Foreground service that rings an alarm (looping sound on the ALARM stream,
 * optional vibration) and shows a full-screen [AlarmActivity]. Also used in
 * "once" mode to play a custom sound for a regular notification.
 */
class AlarmService : Service() {
    companion object {
        const val ACTION_RING = "com.salattracker.app.RING"
        const val ACTION_STOP = "com.salattracker.app.STOP"
        const val ACTION_SNOOZE = "com.salattracker.app.SNOOZE"
        const val BROADCAST_STOPPED = "com.salattracker.app.ALARM_STOPPED"
        const val RING_ID = 4500

        @Volatile
        var current: AlarmEvent? = null
            private set
    }

    private var player: MediaPlayer? = null
    private var vibrator: Vibrator? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private val handler = Handler(Looper.getMainLooper())
    private val autoStop = Runnable { stopRinging() }
    private var fadeRamp: Runnable? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> stopRinging()
            ACTION_SNOOZE -> {
                current?.let { e ->
                    val mins = AlarmStore.snoozeMinutes(this)
                    AlarmStore.addSnooze(
                        this,
                        e.copy(id = e.id + 5_000_000, at = System.currentTimeMillis() + mins * 60_000L,
                            title = "${e.heading} (snoozed)"),
                    )
                    AlarmScheduler.scheduleNext(this)
                }
                stopRinging()
            }
            ACTION_RING -> {
                val json = intent.getStringExtra("event") ?: return START_NOT_STICKY
                val e = AlarmEvent.fromJson(JSONObject(json))
                val once = intent.getBooleanExtra("once", false)
                startRinging(e, once)
            }
            else -> stopSelf()
        }
        return START_NOT_STICKY
    }

    private fun startRinging(e: AlarmEvent, once: Boolean) {
        stopPlayback()
        current = e
        val notification = buildNotification(e, once)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(RING_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        } else {
            startForeground(RING_ID, notification)
        }
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "SalatTracker:alarm").apply {
            acquire(31 * 60_000L)
        }
        play(e, loop = !once)
        if (e.vibrate) vibrate(!once)
        handler.removeCallbacks(autoStop)
        handler.postDelayed(autoStop, if (once) 60_000L else AlarmStore.durationMinutes(this) * 60_000L)
    }

    private fun play(e: AlarmEvent, loop: Boolean) {
        val uri = AlarmScheduler.soundUri(this, e.sound, e.custom) ?: return
        val usage = if (e.style == "alarm") AudioAttributes.USAGE_ALARM else AudioAttributes.USAGE_NOTIFICATION_EVENT
        val attrs = AudioAttributes.Builder().setUsage(usage).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
        fun start(u: android.net.Uri): Boolean = try {
            player = MediaPlayer().apply {
                setAudioAttributes(attrs)
                setDataSource(this@AlarmService, u)
                isLooping = loop
                setOnCompletionListener { if (!loop) handler.postDelayed({ stopRinging() }, 300) }
                prepare()
                start()
            }
            true
        } catch (ex: Exception) {
            player?.release()
            player = null
            false
        }
        if (!start(uri)) {
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)?.let { start(it) }
        }
        if (loop && AlarmStore.fadeIn(this)) startFadeIn()
    }

    /** Starts quietly and reaches full volume after about 30 seconds. */
    private fun startFadeIn() {
        var step = 0
        fun setLevel() {
            val v = (0.15f + step * 0.085f).coerceAtMost(1f)
            try {
                player?.setVolume(v, v)
            } catch (ignored: Exception) {
            }
        }
        setLevel()
        val ramp = object : Runnable {
            override fun run() {
                if (player == null) return
                step++
                setLevel()
                if (step < 10) handler.postDelayed(this, 3000L)
            }
        }
        fadeRamp = ramp
        handler.postDelayed(ramp, 3000L)
    }

    @Suppress("DEPRECATION")
    private fun vibrate(repeat: Boolean) {
        val v: Vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager).defaultVibrator
        } else {
            getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }
        vibrator = v
        val pattern = longArrayOf(0, 600, 400, 600, 1200)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            v.vibrate(VibrationEffect.createWaveform(pattern, if (repeat) 0 else -1))
        } else {
            v.vibrate(pattern, if (repeat) 0 else -1)
        }
    }

    private fun pending(action: String, req: Int): PendingIntent =
        PendingIntent.getService(this, req, Intent(this, AlarmService::class.java).setAction(action),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    private fun buildNotification(e: AlarmEvent, once: Boolean): Notification {
        val full = PendingIntent.getActivity(
            this, 4600,
            Intent(this, AlarmActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_USER_ACTION),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val b = AlarmScheduler.builder(this, AlarmScheduler.CH_RING)
            .setSmallIcon(R.drawable.ic_stat_salat)
            .setContentTitle(e.title)
            .setContentText(e.body.lineSequence().firstOrNull() ?: "")
            .setStyle(Notification.BigTextStyle().bigText(e.body))
            .setColor(Color.rgb(14, 165, 233))
            .setCategory(if (once) Notification.CATEGORY_REMINDER else Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(!once)
            .setContentIntent(if (once) AlarmScheduler.openAppPending(this) else full)
            .addAction(Notification.Action.Builder(null, "Stop", pending(ACTION_STOP, 4601)).build())
        if (!once) {
            b.setFullScreenIntent(full, true)
            b.addAction(Notification.Action.Builder(null, "Snooze ${AlarmStore.snoozeMinutes(this)} min", pending(ACTION_SNOOZE, 4602)).build())
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) legacyPriority(b)
        return b.build()
    }

    @Suppress("DEPRECATION")
    private fun legacyPriority(b: Notification.Builder) {
        b.setPriority(Notification.PRIORITY_MAX)
    }

    private fun stopPlayback() {
        handler.removeCallbacks(autoStop)
        fadeRamp?.let { handler.removeCallbacks(it) }
        fadeRamp = null
        try {
            player?.stop()
        } catch (ignored: Exception) {
        }
        player?.release()
        player = null
        vibrator?.cancel()
        vibrator = null
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
    }

    private fun stopRinging() {
        stopPlayback()
        current = null
        sendBroadcast(Intent(BROADCAST_STOPPED).setPackage(packageName))
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        stopPlayback()
        current = null
        super.onDestroy()
    }
}
