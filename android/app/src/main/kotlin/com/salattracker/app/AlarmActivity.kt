package com.salattracker.app

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Full-screen alarm shown over the lock screen. Built in code for speed. */
class AlarmActivity : Activity() {
    private val stopped = object : BroadcastReceiver() {
        override fun onReceive(c: Context?, i: Intent?) = finish()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        window.statusBarColor = Color.TRANSPARENT
        window.navigationBarColor = Color.TRANSPARENT

        val e = AlarmService.current
        if (e == null) {
            finish()
            return
        }
        setContentView(build(e))

        val filter = IntentFilter(AlarmService.BROADCAST_STOPPED)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(stopped, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag") registerReceiver(stopped, filter)
        }
    }

    override fun onDestroy() {
        try {
            unregisterReceiver(stopped)
        } catch (ignored: Exception) {
        }
        super.onDestroy()
    }

    private fun dp(v: Float) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, resources.displayMetrics)

    private fun text(s: String, sizeSp: Float, alpha: Float = 1f, bold: Boolean = false) = TextView(this).apply {
        text = s
        setTextColor(Color.WHITE)
        this.alpha = alpha
        textSize = sizeSp
        gravity = Gravity.CENTER
        typeface = Typeface.create("sans-serif${if (bold) "-medium" else "-light"}", Typeface.NORMAL)
        setPadding(dp(24f).toInt(), dp(4f).toInt(), dp(24f).toInt(), dp(4f).toInt())
    }

    private fun build(e: AlarmEvent): View {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            background = GradientDrawable(
                GradientDrawable.Orientation.TOP_BOTTOM,
                intArrayOf(Color.rgb(8, 24, 64), Color.rgb(21, 72, 168), Color.rgb(14, 165, 233)),
            )
            setPadding(0, dp(72f).toInt(), 0, dp(48f).toInt())
        }
        val icon = ImageView(this).apply {
            setImageResource(R.mipmap.ic_launcher)
            layoutParams = LinearLayout.LayoutParams(dp(84f).toInt(), dp(84f).toInt())
        }
        root.addView(icon)
        root.addView(text(SimpleDateFormat("EEEE, d MMMM", Locale.getDefault()).format(Date()), 15f, 0.8f).apply {
            setPadding(0, dp(28f).toInt(), 0, 0)
        })
        root.addView(text(e.heading, 54f, bold = true))
        root.addView(text(e.time, 30f, 0.95f))
        root.addView(View(this), LinearLayout.LayoutParams(1, dp(28f).toInt()))
        root.addView(text(e.title, 18f, 0.95f, bold = true))
        root.addView(text(e.body, 16f, 0.85f))
        root.addView(View(this), LinearLayout.LayoutParams(1, 0, 1f))

        fun pill(label: String, filled: Boolean, action: String) = Button(this).apply {
            text = label
            isAllCaps = false
            textSize = 18f
            setTextColor(if (filled) Color.rgb(21, 72, 168) else Color.WHITE)
            background = GradientDrawable().apply {
                cornerRadius = dp(32f)
                if (filled) setColor(Color.WHITE) else {
                    setColor(Color.argb(40, 255, 255, 255))
                    setStroke(dp(1.5f).toInt(), Color.argb(160, 255, 255, 255))
                }
            }
            setOnClickListener {
                startService(Intent(this@AlarmActivity, AlarmService::class.java).setAction(action))
                finish()
            }
        }
        val lp = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(60f).toInt()).apply {
            setMargins(dp(32f).toInt(), dp(8f).toInt(), dp(32f).toInt(), dp(8f).toInt())
        }
        root.addView(pill("Snooze ${AlarmStore.snoozeMinutes(this)} min", false, AlarmService.ACTION_SNOOZE), lp)
        root.addView(pill("Stop", true, AlarmService.ACTION_STOP), lp)
        return root
    }
}
