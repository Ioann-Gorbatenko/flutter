import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'concert_reminders.dart';
import 'yandex_disk_service.dart';

class ScheduleSnapshot {
  ScheduleSnapshot(this.events, this.updatedAt);

  final List<Map<String, dynamic>> events;
  final DateTime? updatedAt;

  List<Map<String, dynamic>> nearestDay(DateTime now) {
    final ordered = [...events]..sort(
      (first, second) =>
          scheduleEventStart(first).compareTo(scheduleEventStart(second)),
    );
    final index = ordered.indexWhere(
      (event) => !scheduleEventStart(event).isBefore(now),
    );
    if (index < 0) return [];
    final day = ordered[index]['date'];
    return ordered.where((event) => event['date'] == day).toList();
  }
}

DateTime scheduleEventStart(Map<String, dynamic> event) {
  final date = event['date'] as DateTime;
  final parts = (event['eventTime'] as String? ?? '').split(':');
  final hour = parts.isEmpty ? null : int.tryParse(parts.first);
  final minute = parts.length < 2 ? null : int.tryParse(parts[1]);
  if (hour == null ||
      minute == null ||
      hour < 0 ||
      hour > 23 ||
      minute < 0 ||
      minute > 59) {
    return date;
  }
  return DateTime(date.year, date.month, date.day, hour, minute);
}

class ScheduleRepository {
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
    try {
      await ConcertReminders.sync(events);
    } catch (error) {
      // The schedule remains available even if Android cannot schedule alarms.
      print('Could not update concert reminders: $error');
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
        'eventTime': item['eventTime']?.toString() ?? '00:00',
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
