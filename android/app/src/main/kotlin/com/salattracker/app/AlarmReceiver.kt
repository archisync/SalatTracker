package com.salattracker.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Fired by AlarmManager. Delivers every alert that is due, then re-arms. */
class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        try {
            val now = System.currentTimeMillis()
            AlarmStore.events(context)
                .filter { it.style != "off" && it.at <= now + 30_000 && it.at > now - 3 * 60_000 }
                .filterNot { AlarmStore.wasDelivered(context, it) }
                .forEach {
                    AlarmStore.markDelivered(context, it)
                    AlarmScheduler.deliver(context, it)
                }
            AlarmScheduler.scheduleNext(context)
        } finally {
            pending.finish()
        }
    }
}

/** Restores the schedule after reboot, app update, or clock/time-zone change. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        AlarmScheduler.scheduleNext(context)
    }
}
