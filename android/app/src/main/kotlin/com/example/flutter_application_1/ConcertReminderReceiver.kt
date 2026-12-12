package com.example.flutter_application_1

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject

class ConcertReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED,
            AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED ->
                ConcertAlarms.restore(context)
            ConcertAlarms.alarmAction ->
                intent.data?.lastPathSegment?.let { ConcertAlarms.deliver(context, it) }
        }
    }
}

internal object ConcertAlarms {
    const val alarmAction = "accord.CONCERT_ALARM"
    const val openAction = "accord.OPEN_CONCERT"
    const val eventExtra = "concert_event"
    private const val channelId = "concert_reminders"
    private const val storageKey = "entries"
    private const val notificationId = 1

    private fun prefs(context: Context) =
        context.getSharedPreferences("accord_concert_alarms", Context.MODE_PRIVATE)

    private fun read(context: Context): Map<String, JSONObject> =
        entries(JSONArray(prefs(context).getString(storageKey, "[]") ?: "[]"))

    private fun entries(array: JSONArray): Map<String, JSONObject> =
        (0 until array.length()).associate { index ->
            val entry = array.getJSONObject(index)
            entry.getString("key") to entry
        }

    private fun save(context: Context, entries: Collection<JSONObject>) {
        prefs(context).edit().putString(storageKey, JSONArray(entries).toString()).apply()
    }

    private fun alarms(context: Context) =
        context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    private fun notifications(context: Context) =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    fun canScheduleExactly(context: Context): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms(context).canScheduleExactAlarms()

    fun notificationsAllowed(context: Context): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && !notifications(context).areNotificationsEnabled()) return false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = notifications(context).getNotificationChannel(channelId)
            if (channel?.importance == NotificationManager.IMPORTANCE_NONE) return false
        }
        return true
    }

    private fun alarmIntent(context: Context, key: String, flags: Int): PendingIntent? =
        PendingIntent.getBroadcast(
            context, 0,
            Intent(context, ConcertReminderReceiver::class.java).apply {
                action = alarmAction
                data = Uri.Builder().scheme("accord").authority("concert-alarm").appendPath(key).build()
            },
            flags or PendingIntent.FLAG_IMMUTABLE
        )

    private fun cancel(context: Context, key: String) {
        alarmIntent(context, key, PendingIntent.FLAG_NO_CREATE)?.let {
            alarms(context).cancel(it)
            it.cancel()
        }
        notifications(context).cancel(key, notificationId)
    }

    fun replace(context: Context, payload: String) {
        val previous = read(context)
        val requested = entries(JSONArray(payload))
        val now = System.currentTimeMillis()
        val active = mutableMapOf<String, JSONObject>()
        for ((key, entry) in requested) {
            val old = previous[key]
            val sameTime = old != null && old.getLong("at") == entry.getLong("at")
            if (sameTime && old?.optBoolean("delivered") == true) {
                entry.put("delivered", true)
            }
            if (entry.getLong("at") > now || sameTime) active[key] = entry
        }
        for ((key, old) in previous) {
            if (active[key]?.optLong("at") != old.getLong("at")) cancel(context, key)
        }
        save(context, active.values)
        for ((key, entry) in active) {
            if (!entry.optBoolean("delivered") && entry.getLong("at") > now) {
                schedule(context, key, entry.getLong("at"))
            }
        }
    }

    fun restore(context: Context) {
        val now = System.currentTimeMillis()
        for ((key, entry) in read(context)) {
            if (!entry.optBoolean("delivered") && entry.getLong("expires") > now) {
                schedule(context, key, maxOf(now, entry.getLong("at")))
            }
        }
    }

    private fun schedule(context: Context, key: String, time: Long) {
        val pending = alarmIntent(context, key, PendingIntent.FLAG_UPDATE_CURRENT) ?: return
        val manager = alarms(context)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            manager.setExact(AlarmManager.RTC_WAKEUP, time, pending)
            return
        }
        if (canScheduleExactly(context)) {
            try {
                manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time, pending)
                return
            } catch (_: SecurityException) {
                // Permission may have changed between the check and scheduling.
            }
        }
        manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time, pending)
    }

    fun deliver(context: Context, key: String) {
        val entries = read(context)
        val entry = entries[key] ?: return
        val now = System.currentTimeMillis()
        if (entry.optBoolean("delivered") || now < entry.getLong("at") ||
            now >= entry.getLong("expires") || !notificationsAllowed(context)
        ) return

        val manager = notifications(context)
        val open = PendingIntent.getActivity(
            context, 0,
            Intent(context, MainActivity::class.java).apply {
                action = openAction
                data = Uri.Builder().scheme("accord").authority("concert").appendPath(key).build()
                flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra(eventExtra, entry.getString("event"))
            },
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(channelId, "Напоминания о концертах", NotificationManager.IMPORTANCE_DEFAULT)
            )
            Notification.Builder(context, channelId)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context).setDefaults(Notification.DEFAULT_ALL)
        }
        val text = entry.getString("body")
        val notification = builder
            .setSmallIcon(R.mipmap.icon_app_hor)
            .setContentTitle(entry.getString("title"))
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setCategory(Notification.CATEGORY_REMINDER)
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        manager.notify(key, notificationId, notification)
        entry.put("delivered", true)
        save(context, entries.values)
    }
}
