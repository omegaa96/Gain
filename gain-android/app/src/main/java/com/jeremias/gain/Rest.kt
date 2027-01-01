package com.jeremias.gain

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

/**
 * A rest ends in a notification, not just on screen.
 *
 * The countdown is driven by a timer, and timers stop when the app is suspended, so
 * with the screen off nothing used to fire. Scheduling the alarm the moment a set is
 * ticked means the phone buzzes on time whether the app is open, in the background,
 * or locked.
 */
class RestAlerts(private val ctx: Context) {

    private val id = "gain.rest"

    fun ask() {
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel("gain", "Rest", NotificationManager.IMPORTANCE_HIGH)
            channel.description = "Rest over"
            nm.createNotificationChannel(channel)
        }
    }

    private fun pending(label: String): PendingIntent {
        val intent = Intent(ctx, RestReceiver::class.java)
        intent.putExtra("label", label)
        var flags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) flags = flags or PendingIntent.FLAG_IMMUTABLE
        return PendingIntent.getBroadcast(ctx, 1, intent, flags)
    }

    fun schedule(atMillis: Long, label: String) {
        val seconds = (atMillis - System.currentTimeMillis()) / 1000.0
        if (seconds <= 0.5) return
        cancel()
        val alarm = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val fire = pending(label)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarm.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, fire)
            } else {
                alarm.setExact(AlarmManager.RTC_WAKEUP, atMillis, fire)
            }
        } catch (e: SecurityException) {
            // No exact-alarm permission on this phone: the inexact one still lands close.
            alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, fire)
        }
    }

    fun cancel() {
        val alarm = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarm.cancel(pending(""))
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(7)
    }
}

class RestReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val label = intent.getStringExtra("label") ?: "Rest over"
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel("gain", "Rest", NotificationManager.IMPORTANCE_HIGH)
            nm.createNotificationChannel(channel)
        }
        val open = Intent(context, MainActivity::class.java)
        var flags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) flags = flags or PendingIntent.FLAG_IMMUTABLE
        val tap = PendingIntent.getActivity(context, 2, open, flags)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            android.app.Notification.Builder(context, "gain")
        } else {
            @Suppress("DEPRECATION")
            android.app.Notification.Builder(context)
        }
        val n = builder
            .setContentTitle("Rest over")
            .setContentText(label)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentIntent(tap)
            .setAutoCancel(true)
            .build()
        nm.notify(7, n)
    }
}
