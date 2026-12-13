import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'concert_reminders.dart';
import 'yandex_disk_service.dart';

const eventVisibilityDuration = Duration(hours: 4);

enum ScheduleEventStatus { upcoming, started, past }

ScheduleEventStatus scheduleEventStatus(
  Map<String, dynamic> event,
  DateTime now,
) {
  final start = scheduleEventStart(event);
  if (now.isBefore(start)) return ScheduleEventStatus.upcoming;
  return now.isBefore(start.add(eventVisibilityDuration))
      ? ScheduleEventStatus.started
      : ScheduleEventStatus.past;
}

class ScheduleSnapshot {
  ScheduleSnapshot(this.events, this.updatedAt);

  final List<Map<String, dynamic>> events;
  final DateTime? updatedAt;

  List<Map<String, dynamic>> activeEvents(DateTime now) =>
      events
          .where(
            (event) =>
                scheduleEventStatus(event, now) != ScheduleEventStatus.past,
          )
          .toList()
        ..sort(
          (first, second) =>
              scheduleEventStart(first).compareTo(scheduleEventStart(second)),
        );
  List<Map<String, dynamic>> nearestDay(DateTime now) {
    final ordered = activeEvents(now);
    if (ordered.isEmpty) return [];
    final day = ordered.first['date'];
    return ordered.where((event) => event['date'] == day).toList();
  }
}

DateTime? scheduleTimeOnDate(DateTime date, Object? value) {
  final match = RegExp(
    r'^(\d{1,2}):(\d{2})(?::\d{2})?$',
  ).firstMatch(value?.toString().trim() ?? '');
  if (match == null) return null;
  final hour = int.parse(match[1]!);
  final minute = int.parse(match[2]!);
  if (hour > 23 || minute > 59) return null;
  return DateTime(date.year, date.month, date.day, hour, minute);
}

DateTime scheduleEventStart(Map<String, dynamic> event) {
  final date = event['date'] as DateTime;
  return scheduleTimeOnDate(date, event['eventTime']) ?? date;
}

String? scheduleAddress(Object? value) {
  final address = value?.toString().trim();
  return address == null || address.isEmpty || address == 'Не указано'
      ? null
      : address;
}

class ScheduleRepository {
  static const _widgetChannel = MethodChannel('accord/schedule_widget');
  static const _cacheKey = 'cached_schedule_data';
  static const _timestampKey = 'cached_schedule_timestamp';
  static Future<ScheduleSnapshot>? _refreshing;

  static Future<ScheduleSnapshot?> readCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(_cacheKey);
      if (cached == null) return null;
      final data = jsonDecode(cached) as Map<String, dynamic>;
      return ScheduleSnapshot(
        _parseEvents(data),
        DateTime.tryParse(
          data['updatedAt'] as String? ?? prefs.getString(_timestampKey) ?? '',
        ),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<ScheduleSnapshot> refresh() =>
      _refreshing ??= _fetch().whenComplete(() => _refreshing = null);

  static Future<ScheduleSnapshot> _fetch() async {
    final connections = await Connectivity().checkConnectivity();
    if (connections.every(
      (connection) => connection == ConnectivityResult.none,
    )) {
      throw const SocketException('Нет подключения к интернету');
    }
    final bytes = await YandexDiskService.fetchFileFromFolder(
      'https://disk.yandex.ru/d/2VqiMia3NJhzlQ',
      'shedule.json',
    ).timeout(const Duration(seconds: 15));
    final decoded = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    final events = _parseEvents(decoded);
    final updatedAt = DateTime.now();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _cacheKey,
      jsonEncode({
        'updatedAt': updatedAt.toIso8601String(),
        'items':
            events
                .map(
                  (event) => {
                    ...event,
                    'date': (event['date'] as DateTime).toIso8601String(),
                  },
                )
                .toList(),
      }),
    );
    if (Platform.isAndroid) {
      try {
        await _widgetChannel.invokeMethod<void>('refresh');
      } on PlatformException catch (error) {
        debugPrint('Could not update the schedule widget: $error');
      } on MissingPluginException catch (error) {
        debugPrint('Schedule widget is unavailable: $error');
      }
    }
    try {
      await ConcertReminders.sync(events);
    } catch (error) {
      // The schedule remains available even if Android cannot schedule alarms.
      debugPrint('Could not update concert reminders: $error');
    }
    return ScheduleSnapshot(events, updatedAt);
  }

  static List<Map<String, dynamic>> _parseEvents(Map<String, dynamic> data) {
    final items = data['items'] as List;
    final events = <Map<String, dynamic>>[];
    for (final item in items.whereType<Map<String, dynamic>>()) {
      final date = DateTime.tryParse(item['date']?.toString() ?? '');
      if (date == null) continue;
      events.add({
        'id': item['id'],
        'date': DateTime(date.year, date.month, date.day),
        'title': item['title']?.toString() ?? 'Без названия',
        'eventTime': item['eventTime']?.toString().trim() ?? '',
        'eventLocation':
            (item['eventLocation'] ?? item['location'])?.toString() ??
            'Не указано',
        'meetingTime': item['meetingTime']?.toString(),
        'meetingLocation': item['meetingLocation']?.toString(),
        'type': item['type']?.toString() ?? 'other',
        'description': item['description']?.toString() ?? '',
      });
    }
    return events;
  }
}
