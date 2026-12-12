import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_application_1/screens/choir_basics_screen.dart';
import 'package:flutter_application_1/screens/help_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Bundles the choir basics PDF for offline access', () async {
    final pdf = await rootBundle.load('assets/learning/choir_basics.pdf');
    expect(
      String.fromCharCodes(pdf.buffer.asUint8List(pdf.offsetInBytes, 5)),
      '%PDF-',
    );
  });

  test('Bundles the original rehearsal poster for offline access', () async {
    final image = await rootBundle.load('assets/learning/rehearsal_poster.jpg');
    expect(image.getUint16(0), 0xffd8);
  });

  testWidgets('Opens the readable rehearsal cheat sheet', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ChoirBasicsScreen()));
    expect(find.text('Основы нотной грамоты'), findsOneWidget);
    await tester.tap(find.text('Шпаргалка на репетицию'));
    await tester.pumpAndSettle();
    expect(find.text('Как найти свою партию'), findsOneWidget);
    expect(find.text('Сколько длится звук'), findsOneWidget);
  });

  test('Bundles all 88 offline piano samples and the support guide', () async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final assets = manifest.listAssets().toSet();

    for (var midi = 21; midi <= 108; midi++) {
      expect(assets, contains('assets/sounds/midi_$midi.mp3'));
    }

    final guide = await rootBundle.loadString('assets/categories.json');
    expect(jsonDecode(guide), isA<List<dynamic>>());
  });

  testWidgets('Finds a task and opens its section', (tester) async {
    mockHelpAsset(tester);
    HelpTopic? opened;
    await tester.pumpWidget(
      MaterialApp(home: HelpScreen(onOpenSection: (topic) => opened = topic)),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'время сбора');
    await tester.pumpAndSettle();
    expect(find.text('Скачать ноты для репетиции'), findsNothing);
    await tester.tap(find.text('Узнать время и место сбора'));
    await tester.pumpAndSettle();
    final openSection = find.text('Перейти в раздел «Расписание»');
    await tester.ensureVisible(openSection);
    await tester.tap(openSection);
    expect(opened, HelpTopic.schedule);
  });

  testWidgets('Opens help scoped to the current section', (tester) async {
    mockHelpAsset(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(actions: const [HelpButton(HelpTopic.piano)]),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Помощь: Пианино'));
    await tester.pumpAndSettle();

    expect(find.text('Взять нужную ноту без интернета'), findsOneWidget);
    expect(find.text('Узнать время и место сбора'), findsNothing);
  });
}

void mockHelpAsset(WidgetTester tester) {
  const path = 'assets/categories.json';
  final bytes = File(path).readAsBytesSync();
  rootBundle.evict(path);
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMessageHandler('flutter/assets', (message) async {
    return const StringCodec().decodeMessage(message) == path
        ? ByteData.sublistView(bytes)
        : null;
  });
  addTearDown(() {
    messenger.setMockMessageHandler('flutter/assets', null);
    rootBundle.evict(path);
  });
}
