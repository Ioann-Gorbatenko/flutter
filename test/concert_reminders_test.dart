import 'package:flutter/material.dart';
import 'package:flutter_application_1/screens/schedule_event_details.dart';
import 'package:flutter_application_1/services/concert_reminders.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> concert(String id, {String? meeting}) => {
  'id': id,
  'type': 'concert',
  'date': DateTime(2026, 12, 12),
  'title': 'Концерт $id',
  'eventTime': '19:00',
  'meetingTime': meeting,
  'meetingLocation': 'Улица Первого сбора, 2',
  'eventLocation': 'Концертная улица, 4',
  'description': '',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Reminders are opt-in and default to one day', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await ConcertReminders.preferences(), (
      enabled: false,
      time: ConcertReminderTime.oneDay,
    ));
    await ConcertReminders.save(true, ConcertReminderTime.midnight);
    expect(await ConcertReminders.preferences(), (
      enabled: true,
      time: ConcertReminderTime.midnight,
    ));
  });

  DateTime trigger(Map<String, dynamic> reminder) =>
      DateTime.fromMillisecondsSinceEpoch(reminder['at'] as int);

  test('Uses the gathering time or the start and plans both concerts', () {
    final planned = ConcertReminders.plan(
      [
        concert('1', meeting: '17:30'),
        concert('2'),
        {...concert('3'), 'type': 'rehearsal'},
      ],
      ConcertReminderTime.twoHours,
      DateTime(2026, 12, 10),
    );

    expect(planned, hasLength(2));
    expect(planned.map(trigger), [
      DateTime(2026, 12, 12, 15, 30),
      DateTime(2026, 12, 12, 17),
    ]);
    expect(planned.first['key'], isNot(planned.last['key']));
  });

  test('Uses local midnight on the day of the concert', () {
    final event = concert('1', meeting: '17:30');
    final planned = ConcertReminders.plan(
      [event],
      ConcertReminderTime.midnight,
      DateTime(2026, 12, 10),
    );
    expect(trigger(planned.single), DateTime(2026, 12, 12));
    expect(
      ConcertReminders.plan(
        [event],
        ConcertReminderTime.midnight,
        DateTime(2026, 12, 13),
      ),
      isEmpty,
    );
  });

  testWidgets('Only real addresses are shown as map links', (tester) async {
    await initializeDateFormatting('ru_RU');
    final event = concert('1', meeting: '17:30');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder:
                (context) => TextButton(
                  onPressed: () => showScheduleEventDetails(context, event),
                  child: const Text('Событие'),
                ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Событие'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.arrow_outward), findsNWidgets(2));
    expect(find.text('Концертная улица, 4'), findsOneWidget);
    await tester.tap(find.text('Закрыть'));
    await tester.pumpAndSettle();

    event['meetingLocation'] = '';
    event['eventLocation'] = 'Не указано';
    await tester.tap(find.text('Событие'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.arrow_outward), findsNothing);
  });
}
