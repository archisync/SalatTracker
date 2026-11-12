package com.salattracker.app

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews

/** Home-screen widget: next prayer with live countdown and today's times. */
class NextPrayerWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { manager.updateAppWidget(it, views(context)) }
    }

    companion object {
        private val NAME_IDS = intArrayOf(R.id.w_n0, R.id.w_n1, R.id.w_n2, R.id.w_n3, R.id.w_n4)
        private val TIME_IDS = intArrayOf(R.id.w_t0, R.id.w_t1, R.id.w_t2, R.id.w_t3, R.id.w_t4)

        fun updateAll(ctx: Context) {
            val mgr = AppWidgetManager.getInstance(ctx)
            val ids = mgr.getAppWidgetIds(ComponentName(ctx, NextPrayerWidget::class.java))
            if (ids.isEmpty()) return
            val v = views(ctx)
            ids.forEach { mgr.updateAppWidget(it, v) }
        }

        private fun views(ctx: Context): RemoteViews {
            val v = RemoteViews(ctx.packageName, R.layout.widget_next_prayer)
            v.setOnClickPendingIntent(R.id.w_root, AlarmScheduler.openAppPending(ctx, 4700))
            val now = System.currentTimeMillis()
            val next = AlarmScheduler.nextPrayer(ctx, now)
            if (next == null) {
                v.setTextViewText(R.id.w_next_name, "Open Salat Tracker")
                v.setTextViewText(R.id.w_next_time, "")
                v.setViewVisibility(R.id.w_countdown, View.GONE)
                return v
            }
            v.setTextViewText(R.id.w_place, AlarmStore.place(ctx).ifEmpty { "Salat Tracker" })
            v.setTextViewText(R.id.w_next_name, next.name)
            v.setTextViewText(R.id.w_next_time, next.label)
            v.setViewVisibility(R.id.w_countdown, View.VISIBLE)
            v.setChronometer(R.id.w_countdown, SystemClock.elapsedRealtime() + (next.at - now), null, true)
            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.N) {
                v.setChronometerCountDown(R.id.w_countdown, true)
            }
            // Show the day that contains the next prayer.
            val day = AlarmStore.days(ctx).firstOrNull { d -> d.times.any { it.fard && it.at == next.at } }
            v.setTextViewText(R.id.w_hijri, day?.hijri ?: "")
            val fard = day?.times?.filter { it.fard } ?: emptyList()
            for (i in 0 until 5) {
                val t = fard.getOrNull(i)
                v.setTextViewText(NAME_IDS[i], t?.name ?: "")
                v.setTextViewText(TIME_IDS[i], t?.label?.replace(" AM", "")?.replace(" PM", "") ?: "")
                val highlight = t != null && t.at == next.at
                v.setTextColor(NAME_IDS[i], if (highlight) 0xFFFFFFFF.toInt() else 0xAAFFFFFF.toInt())
                v.setTextColor(TIME_IDS[i], if (highlight) 0xFFFFFFFF.toInt() else 0xCCFFFFFF.toInt())
            }
            return v
        }
    }
}
