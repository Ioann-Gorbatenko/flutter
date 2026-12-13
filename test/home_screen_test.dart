import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/screens/home_library.dart';
import 'package:flutter_application_1/screens/home_schedule.dart';
import 'package:flutter_application_1/services/catalog_pins.dart';
import 'package:flutter_application_1/services/library_collections.dart';
import 'package:flutter_application_1/services/music_library_repository.dart';
import 'package:flutter_application_1/services/schedule_repository.dart';
import 'package:flutter_application_1/services/schedule_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final day = DateTime(2026, 12, 13);
  final concert = {
    'date': day,
    'title': 'Вечерний концерт',
    'type': 'concert',
    'eventTime': '18:30',
    'meetingTime': '16:00',
    'meetingLocation': 'Служебный вход',
    'eventLocation': 'Большой зал',
  };

  test('Greeting and countdown change at the relevant local times', () {
    DateTime at(int hour, [int minute = 0]) =>
        DateTime(day.year, day.month, day.day, hour, minute);
    expect(homeGreeting(at(4)), 'Доброй ночи!');
    expect(homeGreeting(at(5)), 'Доброе утро!');
    expect(homeGreeting(at(12)), 'Добрый день!');
    expect(homeGreeting(at(18)), 'Добрый вечер!');
    expect(homeGreeting(at(23)), 'Доброй ночи!');
    expect(homeEventCountdown(concert, at(13, 45)), 'До сбора 2 ч 15 мин');
    expect(homeEventCountdown(concert, at(16)), 'До начала 2 ч 30 мин');
    expect(homeEventCountdown(concert, at(18, 30)), 'Мероприятие уже началось');
    expect(homeEventCountdown(concert, at(22, 30)), isEmpty);
    expect(homeEventCountdown({...concert, 'eventTime': ''}, at(13)), isEmpty);
  });

  for (final brightness in Brightness.values) {
    testWidgets('Concert day uses the correct $brightness accent and expires', (
      tester,
    ) async {
      await initializeDateFormatting('ru_RU');
      var now = DateTime(2026, 12, 13, 18, 30);
      var fetches = 0;
      final clock = ValueNotifier(now);
      addTearDown(clock.dispose);
      final colors = ColorScheme.fromSeed(
        seedColor: Colors.indigo,
        brightness: brightness,
      );
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create:
              (_) => ScheduleState(
                readCache: () async => null,
                clock: () => now,
                fetch: () async {
                  fetches++;
                  return ScheduleSnapshot([
                    concert,
                    {
                      'date': DateTime(2026, 12, 14),
                      'title': 'Репетиция',
                      'eventTime': '15:00',
                    },
                  ], now);
                },
              ),
          child: MaterialApp(
            theme: ThemeData(colorScheme: colors),
            home: Scaffold(
              body: ListView(
                children: [HomeSchedule(clock: clock, onOpenSchedule: () {})],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Сегодня выступаем!'), findsOneWidget);
      expect(find.text('Место сбора · Служебный вход'), findsOneWidget);
      expect(find.text('Место проведения · Большой зал'), findsOneWidget);
      expect(
        tester
            .widget<Card>(
              find.ancestor(
                of: find.text('Вечерний концерт'),
                matching: find.byType(Card),
              ),
            )
            .color,
        colors.tertiaryContainer,
      );
      now = now.add(eventVisibilityDuration);
      clock.value = now;
      await tester.pump(eventVisibilityDuration);
      await tester.pumpAndSettle();
      expect(find.text('Сегодня выступаем!'), findsNothing);
      expect(find.text('Добрый вечер!'), findsOneWidget);
      expect(find.text('Вечерний концерт'), findsNothing);
      expect(find.text('Репетиция'), findsOneWidget);
      expect(find.text('Завтра'), findsOneWidget);
      expect(fetches, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'Home shows only a few pinned works and exposes the full list and folders',
    (tester) async {
      final catalog = [
        for (var index = 1; index <= 4; index++)
          {
            'id': 'work$index',
            'title': 'Произведение $index',
            'pdfUrl': 'https://example.test/$index',
          },
      ];
      SharedPreferences.setMockInitialValues({
        MusicLibraryRepository.cacheKey: jsonEncode(catalog),
        'pinned_catalog_items': catalog.map(CatalogPins.keyFor).toList(),
      });
      final collections = LibraryCollections();
      await collections.saveFolder('К концерту', 0xFF6750A4, 'concert');
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => collections),
            ChangeNotifierProvider(create: (_) => MusicLibraryRepository()),
          ],
          child: const MaterialApp(
            home: Scaffold(body: SingleChildScrollView(child: HomeLibrary())),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Произведение 1'), findsOneWidget);
      expect(find.text('Произведение 4'), findsNothing);
      expect(find.text('К концерту'), findsOneWidget);
      await tester.tap(find.text('Все закреплённые'));
      await tester.pumpAndSettle();
      expect(find.text('Произведение 4'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
