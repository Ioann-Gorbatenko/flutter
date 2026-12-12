import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum ConcertReminderTime {
  twoHours('За 2 часа', Duration(hours: 2)),
  oneDay('За 24 часа', Duration(days: 1)),
  threeDays('За 3 дня', Duration(days: 3)),
  midnight('В 00:00 в день концерта', Duration.zero);

  const ConcertReminderTime(this.label, this.advance);
  final String label;
  final Duration advance;
}

class ConcertReminders {
  static const channel = MethodChannel('accord/concert_reminders');
  static const _enabledKey = 'concert_reminders_enabled';
  static const _timeKey = 'concert_reminders_time';

  static bool get supported => !kIsWeb && Platform.isAndroid;

  static Future<({bool enabled, ConcertReminderTime time})>
  preferences() async {
    final prefs = await SharedPreferences.getInstance();
    return (
      enabled: prefs.getBool(_enabledKey) ?? false,
      time: ConcertReminderTime.values.firstWhere(
        (time) => time.name == prefs.getString(_timeKey),
        orElse: () => ConcertReminderTime.oneDay,
      ),
    );
  }

  static Future<void> save(bool enabled, ConcertReminderTime time) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_timeKey, time.name);
    await prefs.setBool(_enabledKey, enabled);
  }

  static Future<void> sync(List<Map<String, dynamic>> events) async {
    if (!supported) return;
    final settings = await preferences();
    final planned =
        settings.enabled ? plan(events, settings.time, DateTime.now()) : [];
    await channel.invokeMethod<void>('replace', jsonEncode(planned));
  }

  static List<Map<String, dynamic>> plan(
    List<Map<String, dynamic>> events,
    ConcertReminderTime time,
    DateTime now,
  ) {
    final reminders = <String, Map<String, dynamic>>{};
    for (final event in events) {
      if (event['type'] != 'concert' || event['date'] is! DateTime) continue;
      final date = event['date'] as DateTime;
      final start = _timeOnDate(date, event['eventTime']);
      if (start == null || !start.isAfter(now)) continue;
      final meeting = _timeOnDate(date, event['meetingTime']);
      final trigger =
          time == ConcertReminderTime.midnight
              ? DateTime(date.year, date.month, date.day)
              : (meeting ?? start).subtract(time.advance);
      final identity = event['id']?.toString().trim();
      final key =
          sha256
              .convert(
                utf8.encode(
                  jsonEncode([
                    date.toIso8601String(),
                    if (identity != null && identity.isNotEmpty)
                      identity
                    else ...[
                      event['title'],
                      event['eventTime'],
                      event['eventLocation'],
                    ],
                  ]),
                ),
              )
              .toString();
      final location = [
            if (meeting != null) event['meetingLocation'],
            event['eventLocation'],
          ]
          .whereType<String>()
          .map((value) => value.trim())
          .firstWhere(
            (value) => value.isNotEmpty && value != 'Не указано',
            orElse: () => '',
          );
      final day = date.day.toString().padLeft(2, '0');
      final month = date.month.toString().padLeft(2, '0');
      final details = [
        '$day.$month',
        if (meeting != null) 'Сбор в ${event['meetingTime']}',
        'Начало в ${event['eventTime']}',
        if (location.isNotEmpty) location,
      ].join(' · ');
      reminders[key] = {
        'key': key,
        'at': trigger.millisecondsSinceEpoch,
        'expires': start.millisecondsSinceEpoch,
        'title': event['title'] ?? 'Предстоящий концерт',
        'body': details,
        'event': jsonEncode({...event, 'date': date.toIso8601String()}),
      };
    }
    return reminders.values.toList();
  }

  static DateTime? _timeOnDate(DateTime date, Object? value) {
    final match = RegExp(
      r'^(\d{1,2}):(\d{2})(?::\d{2})?$',
    ).firstMatch(value?.toString().trim() ?? '');
    if (match == null) return null;
    final hour = int.parse(match[1]!);
    final minute = int.parse(match[2]!);
    if (hour > 23 || minute > 59) return null;
    return DateTime(date.year, date.month, date.day, hour, minute);
  }

  static Future<void> listen(ValueChanged<Map<String, dynamic>> onOpen) async {
    if (!supported) return;
    void receive(String payload) {
      try {
        final event = jsonDecode(payload) as Map<String, dynamic>;
        event['date'] = DateTime.parse(event['date'] as String);
        onOpen(event);
      } catch (error) {
        debugPrint('Could not decode notification event: $error');
      }
    }

    channel.setMethodCallHandler((call) async {
      if (call.method == 'openConcert' && call.arguments is String) {
        receive(call.arguments as String);
      }
    });
    final initial = await channel.invokeMethod<String>('initialConcert');
    if (initial != null) receive(initial);
  }
}
