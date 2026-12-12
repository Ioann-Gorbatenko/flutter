import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/screens/music_screen.dart';
import 'package:flutter_application_1/screens/theme_provider.dart';
import 'package:flutter_application_1/services/audio_cache_service.dart';
import 'package:flutter_application_1/services/catalog_availability.dart';
import 'package:flutter_application_1/services/catalog_pins.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Long press pins a track and shows a marker only on the pinned row',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'cachedLibrary': jsonEncode([
          {'id': 'first', 'title': 'А'},
          {'id': 'second', 'title': 'Б'},
        ]),
      });
      await tester.pumpWidget(MaterialApp(home: MusicScreen()));
      await tester.pump();
      expect(find.byIcon(Icons.push_pin_outlined), findsNothing);
      await tester.longPress(find.text('Б'));
      await tester.pump();
      expect(find.text('Мои произведения'), findsOneWidget);
      expect(find.byIcon(Icons.push_pin_outlined), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Б')).dy,
        lessThan(tester.getTopLeft(find.text('А')).dy),
      );
      await tester.longPress(find.text('Б'));
      await tester.pump();
      expect(find.byIcon(Icons.push_pin_outlined), findsNothing);
    },
  );

  test('Light theme labels retain contrast on a pale surface', () {
    final theme = ThemeProvider().themeData;
    final label = theme.textTheme.labelLarge!.color!;
    final background = theme.colorScheme.surfaceContainerHighest;
    final luminance = Color.alphaBlend(label, background).computeLuminance();
    expect(
      (background.computeLuminance() + 0.05) / (luminance + 0.05),
      greaterThanOrEqualTo(4.5),
    );
  });

  test('Pins persist and follow the same work across catalog views', () async {
    SharedPreferences.setMockInitialValues({});
    final first = <String, dynamic>{'id': 'first', 'title': 'А'};
    final second = <String, dynamic>{'id': 'second', 'title': 'Б'};
    final sameWork = <String, dynamic>{'id': 'second', 'title': 'Б (ноты)'};

    await CatalogPins.toggle(second);
    await CatalogPins.load();
    expect(CatalogPins.pinnedFirst([first, sameWork]), [sameWork, first]);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('pinned_catalog_items'), ['id:second']);

    await CatalogPins.toggle(sameWork);
    expect(CatalogPins.pinnedFirst([first, second]), [first, second]);
  });

  test(
    'Recognizes current and legacy recordings and distinguishes partial downloads',
    () {
      final work = <String, dynamic>{
        'id': 'piece',
        'title': 'Песня: концерт',
        'audio': [
          {'id': 'one', 'url': 'https://example.invalid/one'},
          {'id': 'two', 'url': 'https://example.invalid/two'},
          {'id': 'without-url'},
        ],
      };

      final first = AudioCacheService.fileName('https://example.invalid/one');
      final partial = CatalogAvailability(
        pdf: {'Песня_ концерт.pdf'},
        audio: {first},
      );
      expect(partial.hasNotes(work), isFalse);
      expect(partial.musicStatus(work), 'Офлайн доступно записей: 1 из 2');
      final full = CatalogAvailability(audio: {first, 'piece_two.mp3'});
      expect(full.musicStatus(work), 'Все записи доступны офлайн');
      expect(const CatalogAvailability().musicStatus(work), isNull);
    },
  );

  test('PDF availability follows the URL and ignores title-based copies', () {
    final old = {'title': 'Песня', 'pdfUrl': 'https://example.invalid/one'};
    final updated = {...old, 'pdfUrl': 'https://example.invalid/two'};
    final renamed = {...old, 'title': 'Другая запись'};
    final name = CatalogAvailability.pdfFileName(old)!;
    expect(name, matches(r'^[a-f0-9]{64}\.pdf$'));
    expect(CatalogAvailability.pdfFileName(renamed), name);
    final cached = CatalogAvailability(pdf: {name, 'Песня.pdf'});
    expect(cached.hasNotes(old), isTrue);
    expect(cached.hasNotes(updated), isFalse);
    expect(cached.hasNotes({'title': 'Песня', 'pdfUrl': ' '}), isFalse);
  });
}
