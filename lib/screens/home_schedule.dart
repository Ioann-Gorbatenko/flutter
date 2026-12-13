import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../services/schedule_repository.dart';
import '../services/schedule_state.dart';
import 'schedule_event_details.dart';

String homeGreeting(DateTime now) => switch (now.hour) {
  < 5 => 'Доброй ночи!',
  < 12 => 'Доброе утро!',
  < 18 => 'Добрый день!',
  < 23 => 'Добрый вечер!',
  _ => 'Доброй ночи!',
};

String homeEventCountdown(Map<String, dynamic> event, DateTime now) {
  final date = event['date'] as DateTime;
  final start = scheduleTimeOnDate(date, event['eventTime']);
  if (start == null) return '';
  if (!now.isBefore(start)) {
    return scheduleEventStatus(event, now) == ScheduleEventStatus.started
        ? 'Мероприятие уже началось'
        : '';
  }
  final meeting = scheduleTimeOnDate(date, event['meetingTime']);
  final beforeMeeting =
      meeting != null && meeting.isBefore(start) && now.isBefore(meeting);
  final remaining = (beforeMeeting ? meeting : start).difference(now);
  final minutes = (remaining.inSeconds / 60).ceil().clamp(1, 999999);
  final time = [
    if (minutes >= 1440) '${minutes ~/ 1440} дн.',
    if (minutes % 1440 >= 60) '${(minutes % 1440) ~/ 60} ч',
    if (minutes < 60 || minutes % 60 != 0) '${minutes % 60} мин',
  ].join(' ');
  return '${beforeMeeting ? 'До сбора' : 'До начала'} $time';
}

class HomeSchedule extends StatelessWidget {
  const HomeSchedule({
    super.key,
    required this.clock,
    required this.onOpenSchedule,
  });

  final ValueListenable<DateTime> clock;
  final VoidCallback onOpenSchedule;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final schedule = context.watch<ScheduleState>();
    final now = schedule.now;
    final snapshot = schedule.snapshot;
    final upcoming = snapshot?.nearestDay(now) ?? [];
    final concertDay =
        snapshot
            ?.activeEvents(now)
            .any(
              (event) =>
                  event['type'] == 'concert' &&
                  DateUtils.isSameDay(now, event['date'] as DateTime),
            ) ??
        false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ValueListenableBuilder<DateTime>(
          valueListenable: clock,
          builder: (context, current, _) {
            final greeting =
                concertDay ? 'Сегодня выступаем!' : homeGreeting(current);
            return TweenAnimationBuilder<double>(
              key: ValueKey(greeting),
              tween: Tween(begin: 0, end: 1),
              duration:
                  MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
              builder:
                  (_, value, child) => Opacity(opacity: value, child: child),
              child: Text(
                greeting,
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: concertDay ? colors.tertiary : colors.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 20),
        Text('Ближайшие события', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        if (upcoming.isEmpty)
          _EmptySchedule(loading: schedule.loading, available: snapshot != null)
        else ...[
          Text(
            _dayLabel(upcoming.first['date'] as DateTime, now),
            style: theme.textTheme.bodyLarge?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          for (final (index, event) in upcoming.indexed) ...[
            if (index > 0) const SizedBox(height: 10),
            _EventCard(
              event: event,
              clock: clock,
              asOf: now,
              concertDay: concertDay,
              featured: index == 0,
            ),
          ],
        ],
        if (schedule.error != null && snapshot != null)
          Padding(
            padding: const EdgeInsets.only(top: 8, left: 4),
            child: Text(
              'Показано сохранённое расписание',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: onOpenSchedule,
          style: TextButton.styleFrom(
            backgroundColor: colors.surfaceContainerHigh,
            foregroundColor: colors.onSurface,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
          child: const Row(
            children: [
              Icon(Icons.calendar_today_outlined),
              SizedBox(width: 12),
              Expanded(child: Text('Всё расписание')),
              Icon(Icons.chevron_right),
            ],
          ),
        ),
      ],
    );
  }

  String _dayLabel(DateTime date, DateTime now) {
    if (DateUtils.isSameDay(date, now)) return 'Сегодня';
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    if (DateUtils.isSameDay(date, tomorrow)) return 'Завтра';
    final formatted = DateFormat('EEEE, d MMMM', 'ru_RU').format(date);
    return toBeginningOfSentenceCase(formatted);
  }
}

class _EmptySchedule extends StatelessWidget {
  const _EmptySchedule({required this.loading, required this.available});

  final bool loading;
  final bool available;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colors.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (loading) ...[
              const Text('Загружаем расписание…'),
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ] else
              Row(
                children: [
                  Icon(Icons.event_available_outlined, color: colors.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      available
                          ? 'Ближайших событий пока нет'
                          : 'Расписание пока недоступно',
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard({
    required this.event,
    required this.clock,
    required this.asOf,
    required this.concertDay,
    required this.featured,
  });

  final Map<String, dynamic> event;
  final ValueListenable<DateTime> clock;
  final DateTime asOf;
  final bool concertDay;
  final bool featured;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final concert = event['type'] == 'concert';
    final accent =
        concertDay &&
        concert &&
        DateUtils.isSameDay(event['date'] as DateTime, asOf);
    final background =
        accent
            ? colors.tertiaryContainer
            : featured
            ? colors.primaryContainer
            : colors.surfaceContainer;
    final foreground =
        accent
            ? colors.onTertiaryContainer
            : featured
            ? colors.onPrimaryContainer
            : colors.onSurface;
    final date = event['date'] as DateTime;
    final meeting = scheduleTimeOnDate(date, event['meetingTime']);
    final start = scheduleTimeOnDate(date, event['eventTime']);
    final venue = scheduleAddress(event['eventLocation']);
    final gathering = scheduleAddress(event['meetingLocation']);
    final separate = gathering != null && gathering != venue;
    final clockFormat = DateFormat.Hm();
    void showDetails() => showScheduleEventDetails(context, event);

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      color: background,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: InkWell(
        onTap: showDetails,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    concert
                        ? Icons.mic_outlined
                        : event['type'] == 'rehearsal'
                        ? Icons.groups_outlined
                        : Icons.event_outlined,
                    color: foreground,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      event['title']?.toString() ?? 'Мероприятие',
                      style: (featured
                              ? theme.textTheme.titleLarge
                              : theme.textTheme.titleMedium)
                          ?.copyWith(
                            color: foreground,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                ],
              ),
              if (meeting != null || start != null) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 16,
                  runSpacing: 4,
                  children: [
                    if (meeting != null)
                      Text(
                        'Сбор в ${clockFormat.format(meeting)}',
                        style: TextStyle(color: foreground),
                      ),
                    if (start != null)
                      Text(
                        'Начало в ${clockFormat.format(start)}',
                        style: TextStyle(color: foreground),
                      ),
                  ],
                ),
              ],
              if (separate)
                ScheduleAddressLink(
                  gathering,
                  label: 'Место сбора · $gathering',
                  color: foreground,
                ),
              if (venue != null)
                ScheduleAddressLink(
                  venue,
                  label: separate ? 'Место проведения · $venue' : venue,
                  color: foreground,
                ),
              ValueListenableBuilder<DateTime>(
                valueListenable: clock,
                builder: (_, now, _) {
                  final countdown = homeEventCountdown(
                    event,
                    now.isBefore(asOf) ? asOf : now,
                  );
                  if (countdown.isEmpty) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      countdown,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  );
                },
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: showDetails,
                  style: TextButton.styleFrom(foregroundColor: foreground),
                  child: const Text('Подробнее'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
