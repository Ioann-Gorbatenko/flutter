import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/screens/home_screen.dart';
import 'package:flutter_application_1/services/schedule_repository.dart';
import 'package:flutter_application_1/services/schedule_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Shows every event on the nearest day with an upcoming event', () {
    Map<String, dynamic> event(int day, String time) => {
      'date': DateTime(2026, 12, day),
      'eventTime': time,
    };

    final snapshot = ScheduleSnapshot([
      event(10, '12:00'),
      event(9, '20:00'),
      event(8, '18:00'),
      event(9, '09:00'),
    ], null);

    expect(
      snapshot
          .nearestDay(DateTime(2026, 12, 9, 15))
          .map((event) => event['eventTime']),
      ['20:00'],
    );
    expect(snapshot.nearestDay(DateTime(2026, 12, 11)), isEmpty);
  });

  test('An event stays visible for four hours across midnight', () {
    final event = {
      'date': DateTime(2026, 12, 12),
      'eventTime': '22:30',
      'meetingTime': '19:00',
    };
    final snapshot = ScheduleSnapshot([event], null);
    expect(
      scheduleEventStatus(event, DateTime(2026, 12, 12, 22, 29)),
      ScheduleEventStatus.upcoming,
    );
    expect(snapshot.nearestDay(DateTime(2026, 12, 13, 1, 30)), [event]);
    expect(
      scheduleEventStatus(event, DateTime(2026, 12, 13, 2, 29)),
      ScheduleEventStatus.started,
    );
    expect(snapshot.activeEvents(DateTime(2026, 12, 13, 2, 30)), isEmpty);
    expect(snapshot.events, [event]);
  });

  test('Reads the previous schedule cache and skips invalid dates', () async {
    SharedPreferences.setMockInitialValues({
      'cached_schedule_timestamp': '2026-12-08T10:00:00',
      'cached_schedule_data': jsonEncode({
        'items': [
          {'date': '2026-12-09', 'title': 'Репетиция', 'location': 'Зал'},
          {'date': 'invalid', 'title': 'Некорректная запись'},
        ],
      }),
    });

    final cached = (await ScheduleRepository.readCache())!;
    expect(cached.updatedAt, DateTime(2026, 12, 8, 10));
    expect(cached.events.single['eventLocation'], 'Зал');
  });

  testWidgets('Expiry updates listeners without another network request', (
    tester,
  ) async {
    var now = DateTime(2026, 12, 12, 23, 59, 59);
    final snapshot = ScheduleSnapshot([
      {'date': DateTime(2026, 12, 12), 'eventTime': '20:00'},
    ], now);
    var requests = 0;
    final state = ScheduleState(
      readCache: () async => null,
      fetch: () async {
        requests++;
        return snapshot;
      },
      clock: () => now,
    );
    addTearDown(state.dispose);
    var notifications = 0;
    state.addListener(() => notifications++);
    await tester.pump();
    expect(state.snapshot!.activeEvents(state.now), hasLength(1));
    final before = notifications;
    now = now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(notifications, before + 1);
    expect(state.snapshot!.activeEvents(state.now), isEmpty);
    expect(requests, 1);
  });

  testWidgets('Home opens either event from the next scheduled day', (
    tester,
  ) async {
    await initializeDateFormatting('ru_RU');
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final nextDay = tomorrow.add(const Duration(days: 1));
    SharedPreferences.setMockInitialValues({
      'cached_schedule_data': jsonEncode({
        'items': [
          {
            'date': tomorrow.toIso8601String(),
            'title': 'Репетиция',
            'eventTime': '10:00',
          },
          {
            'date': tomorrow.toIso8601String(),
            'title': 'Концерт',
            'eventTime': '20:00',
            'description': 'Концертный зал',
          },
          {
            'date': nextDay.toIso8601String(),
            'title': 'Другая дата',
            'eventTime': '12:00',
          },
        ],
      }),
    });

    var requests = 0;
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create:
            (_) => ScheduleState(
              fetch: () async {
                requests++;
                throw StateError('Offline');
              },
            ),
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Репетиция'), findsOneWidget);
    expect(find.text('Концерт'), findsOneWidget);
    expect(find.text('Другая дата'), findsNothing);
    await tester.tap(find.text('Концерт'));
    await tester.pumpAndSettle();
    expect(find.text('Концертный зал'), findsOneWidget);

    await tester.tap(find.text('Закрыть'));
    await tester.pumpAndSettle();
    final scheduleButton = find.widgetWithText(TextButton, 'Всё расписание');
    await tester.ensureVisible(scheduleButton);
    final button = tester.getRect(scheduleButton);
    await tester.tapAt(Offset(button.right - 12, button.center.dy));
    await tester.pumpAndSettle();
    expect(find.text('Расписание'), findsOneWidget);
    expect(requests, 1);
    await tester.tap(find.text('Список'));
    await tester.pumpAndSettle();
    expect(find.text('Репетиция'), findsOneWidget);
    await tester.drag(find.text('Репетиция'), const Offset(0, 360));
    await tester.pumpAndSettle();
    expect(requests, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
