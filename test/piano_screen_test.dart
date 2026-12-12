import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_application_1/screens/piano_screen.dart';
import 'package:flutter_piano_pro/flutter_piano_pro.dart';
import 'package:flutter_piano_pro/note_model.dart';
import 'package:flutter_piano_pro/note_names.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'Piano shows and highlights keys before sound preparation finishes',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final preparing = Completer<void>();
      final commands = <MethodCall>[];
      const channel = MethodChannel('accord/piano');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        commands.add(call);
        if (call.method == 'prepare') await preparing.future;
        return null;
      });

      await tester.pumpWidget(const MaterialApp(home: PianoPage()));
      await tester.pump();
      final finder = find.byType(PianoPro);
      expect(finder, findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      final note = NoteModel.fromMidiNoteNumber(60, NoteType.english);

      tester.widget<PianoPro>(finder).onTapDown!(note, 1);
      tester.widget<PianoPro>(finder).onTapDown!(note, 2);
      await tester.pump();
      expect(tester.widget<PianoPro>(finder).buttonColors, contains(60));
      expect(commands.where((call) => call.method == 'play'), hasLength(2));

      tester.widget<PianoPro>(finder).onTapUp!(1);
      await tester.pump();
      expect(tester.widget<PianoPro>(finder).buttonColors, contains(60));
      tester.widget<PianoPro>(finder).onTapUp!(2);
      await tester.pump();
      expect(tester.widget<PianoPro>(finder).buttonColors, isEmpty);

      preparing.complete();
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      );
    },
  );
}
