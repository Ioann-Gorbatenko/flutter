package com.example.flutter_application_1

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeParseException

class ScheduleWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        refresh(context)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        refresh(context)
    }

    override fun onDisabled(context: Context) {
        val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarms.cancel(boundaryIntent(context))
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            updateAtBoundary, Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED -> refresh(context)
        }
    }

    companion object {
        const val openAction = "com.example.flutter_application_1.OPEN_WIDGET_EVENT"
        private const val updateAtBoundary = "com.example.flutter_application_1.UPDATE_WIDGET_BOUNDARY"

        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, ScheduleWidgetProvider::class.java)
            val ids = manager.getAppWidgetIds(component)
            if (ids.isEmpty()) return

            val events = readSchedule(context)
            val now = Instant.now()
            val zone = ZoneId.systemDefault()
            val timeline = ScheduleWidgetTimeline.at(events.orEmpty(), now, zone)
            for (id in ids) {
                val options = manager.getAppWidgetOptions(id)
                val expanded = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH) >= 220 &&
                    options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT) >= 100
                val views = render(context, id, timeline, events != null, expanded, now, zone)
                manager.updateAppWidget(id, views)
            }
            scheduleRefresh(context, timeline.nextChange)
        }

        private fun readSchedule(context: Context): List<WidgetEvent>? {
            // Read the same legacy SharedPreferences cache as ScheduleRepository.
            val preferences = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            return try {
                val cache = preferences.getString("flutter.cached_schedule_data", null) ?: return null
                val items = JSONObject(cache).getJSONArray("items")
                (0 until items.length()).mapNotNull { index -> items.optJSONObject(index)?.toEvent() }
            } catch (error: Exception) {
                Log.w("AccordWidget", "Could not read the schedule cache", error)
                null
            }
        }

        private fun JSONObject.text(key: String): String? =
            if (isNull(key)) null else optString(key).trim().takeIf { it.isNotEmpty() && it != "Не указано" }

        private fun JSONObject.toEvent(): WidgetEvent? {
            val date = text("date") ?: return null
            val day = try {
                LocalDate.parse(date.substringBefore('T').substringBefore(' '))
            } catch (_: DateTimeParseException) {
                return null
            }
            val venue = text("eventLocation") ?: text("location")
            return WidgetEvent(
                day = day,
                startTime = parseWidgetTime(text("eventTime")),
                meetingTime = parseWidgetTime(text("meetingTime")),
                title = text("title") ?: "Мероприятие",
                venue = venue,
                gathering = text("meetingLocation"),
                concert = text("type") == "concert",
                payload = apply {
                    put("date", day.toString())
                    put("title", text("title") ?: "Мероприятие")
                    put("eventLocation", venue ?: JSONObject.NULL)
                }.toString(),
            )
        }

        private fun render(
            context: Context,
            id: Int,
            timeline: ScheduleWidgetTimeline,
            hasCache: Boolean,
            expanded: Boolean,
            now: Instant,
            zone: ZoneId,
        ): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.schedule_widget)
            fun line(viewId: Int, text: String?) {
                views.setViewVisibility(viewId, if (text.isNullOrBlank()) View.GONE else View.VISIBLE)
                views.setTextViewText(viewId, text.orEmpty())
            }
            val event = timeline.event
            if (timeline.concertDay) {
                views.setInt(R.id.widget_root, "setBackgroundResource", R.drawable.schedule_widget_concert)
            }
            line(R.id.widget_brand, when {
                expanded && timeline.concertDay -> "Аккорд · День концерта"
                expanded -> "Аккорд · Ближайшее событие"
                else -> "Аккорд"
            })
            if (event == null) {
                line(R.id.widget_title, if (hasCache) "Пока нет событий" else "Нет расписания")
                line(R.id.widget_date, if (hasCache) null else "Откройте приложение")
                line(R.id.widget_details, null)
                line(R.id.widget_location, null)
            } else {
                val day = widgetDayLabel(event.day, now.atZone(zone).toLocalDate(), expanded)
                val start = event.startTime?.let(::widgetTimeLabel)
                val meeting = event.meetingTime?.let(::widgetTimeLabel)
                line(R.id.widget_title, event.title)
                line(R.id.widget_date, if (!expanded && start != null) "$day, $start" else day)
                val details = if (expanded) listOfNotNull(
                    meeting?.let { "Сбор в $it" },
                    start?.let { "Начало в $it" },
                ).joinToString(" · ") else listOfNotNull(
                    meeting?.takeIf { event.meeting(zone)?.isAfter(now) == true }?.let { "Сбор в $it" },
                    event.widgetCountdown(now, zone),
                ).firstOrNull()
                line(R.id.widget_details, details)
                val place = when {
                    event.gathering == null || event.gathering == event.venue -> event.venue
                    event.meeting(zone)?.isAfter(now) == true -> "Место сбора · ${event.gathering}"
                    else -> event.venue ?: "Место сбора · ${event.gathering}"
                }
                line(R.id.widget_location, place.takeIf { expanded })
            }

            val launch = Intent(context, MainActivity::class.java)
                .setAction(openAction)
                .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            if (event != null) launch.putExtra(ConcertAlarms.eventExtra, event.payload)
            val tap = PendingIntent.getActivity(
                context, id, launch, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            views.setOnClickPendingIntent(R.id.widget_root, tap)
            return views
        }

        private fun scheduleRefresh(context: Context, whenToRefresh: Instant?) {
            val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val operation = boundaryIntent(context)
            alarms.cancel(operation)
            if (whenToRefresh == null) return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarms.setAndAllowWhileIdle(AlarmManager.RTC, whenToRefresh.toEpochMilli(), operation)
            } else {
                alarms.set(AlarmManager.RTC, whenToRefresh.toEpochMilli(), operation)
            }
        }

        private fun boundaryIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, ScheduleWidgetProvider::class.java).setAction(updateAtBoundary),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
