package com.example.flutter_application_1

import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

internal data class WidgetEvent(
    val day: LocalDate,
    val startTime: LocalTime?,
    val meetingTime: LocalTime?,
    val title: String,
    val venue: String?,
    val gathering: String?,
    val concert: Boolean,
    val payload: String,
) {
    fun start(zone: ZoneId): Instant = at(startTime ?: LocalTime.MIDNIGHT, zone)

    fun meeting(zone: ZoneId): Instant? = meetingTime?.let { at(it, zone) }
        ?.takeIf { startTime != null && it.isBefore(start(zone)) }

    fun expires(zone: ZoneId): Instant = start(zone).plus(Duration.ofHours(4))

    private fun at(time: LocalTime, zone: ZoneId): Instant = day.atTime(time).atZone(zone).toInstant()
}

internal data class ScheduleWidgetTimeline(
    val event: WidgetEvent?,
    val concertDay: Boolean,
    val nextChange: Instant?,
) {
    companion object {
        fun at(events: List<WidgetEvent>, now: Instant, zone: ZoneId): ScheduleWidgetTimeline {
            val today = now.atZone(zone).toLocalDate()
            val active = events.filter { now.isBefore(it.expires(zone)) }
            val nearest = active.minByOrNull { it.start(zone) }
            val concerts = active.filter { it.concert && it.day == today }
            val nextChange = if (nearest == null) null else listOfNotNull(
                today.plusDays(1).atStartOfDay(zone).toInstant(),
                nearest.meeting(zone),
                nearest.start(zone),
                nearest.expires(zone),
                concerts.maxOfOrNull { it.expires(zone) },
            ).filter { now.isBefore(it) }.minOrNull()
            return ScheduleWidgetTimeline(nearest, concerts.isNotEmpty(), nextChange)
        }
    }
}

private val timePattern = Regex("""^(\d{1,2}):(\d{2})(?::\d{2})?$""")
private val russian = Locale.forLanguageTag("ru-RU")
private val dateFormat = DateTimeFormatter.ofPattern("d MMMM, EEEE", russian)
private val shortDateFormat = DateTimeFormatter.ofPattern("d MMM", russian)
private val clockFormat = DateTimeFormatter.ofPattern("HH:mm", russian)

internal fun parseWidgetTime(value: String?): LocalTime? {
    val match = timePattern.matchEntire(value?.trim().orEmpty()) ?: return null
    val hour = match.groupValues[1].toInt()
    val minute = match.groupValues[2].toInt()
    return if (hour < 24 && minute < 60) LocalTime.of(hour, minute) else null
}

internal fun widgetDayLabel(day: LocalDate, today: LocalDate, expanded: Boolean = true): String = when (day) {
    today -> "Сегодня"
    today.plusDays(1) -> "Завтра"
    else -> day.format(if (expanded) dateFormat else shortDateFormat)
}

internal fun widgetTimeLabel(time: LocalTime): String = time.format(clockFormat)

internal fun WidgetEvent.widgetCountdown(now: Instant, zone: ZoneId): String? {
    if (startTime == null) return null
    if (!now.isBefore(start(zone))) return "Уже началось"
    val meeting = meeting(zone)?.takeIf { now.isBefore(it) }
    val minutes = Duration.between(now, meeting ?: start(zone)).toMinutes()
    val remaining = when {
        minutes >= 1440 -> " ≈${(minutes + 720) / 1440} дн."
        minutes >= 60 -> " ≈${(minutes + 30) / 60} ч"
        else -> " <1 ч"
    }
    return (if (meeting != null) "До сбора" else "До начала") + remaining
}
