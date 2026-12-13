import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_application_1/screens/main_navigation.dart';
import 'package:flutter_application_1/screens/pdf_viewer_screen.dart';
import 'package:flutter_application_1/screens/piano_screen.dart';
import 'package:flutter_application_1/screens/theme_provider.dart';
import 'package:flutter_application_1/services/library_collections.dart';
import 'package:flutter_application_1/services/library_downloads.dart';
import 'package:flutter_application_1/services/music_library_repository.dart';
import 'package:flutter_application_1/services/music_playback.dart';
import 'package:flutter_application_1/services/pdf_sequence.dart';
import 'package:flutter_application_1/services/schedule_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _work = <String, dynamic>{
  'id': 'song',
  'title': 'Тестовое произведение',
  'audio': [
    <String, dynamic>{'id': '1', 'url': 'first', 'title': 'Первая запись'},
    <String, dynamic>{'id': '2', 'url': 'second', 'title': 'Вторая запись'},
  ],
};

class _Audio extends Fake implements AudioPlayer {
  final states = StreamController<PlayerState>.broadcast();
  final events = StreamController<PlaybackEvent>.broadcast();
  final ticks = StreamController<Duration>.broadcast();
  final paths = <String>[];
  @override
  bool playing = false;
  @override
  ProcessingState processingState = ProcessingState.idle;
  @override
  Duration position = Duration.zero;
  @override
  Duration get duration => const Duration(seconds: 60);
  @override
  Duration get bufferedPosition => duration;
  @override
  double speed = 1;
  @override
  LoopMode loopMode = LoopMode.off;
  @override
  Stream<PlayerState> get playerStateStream => states.stream;
  @override
  Stream<PlaybackEvent> get playbackEventStream => events.stream;
  @override
  Stream<Duration> get positionStream => ticks.stream;

  void _emit() {
    states.add(PlayerState(playing, processingState));
    ticks.add(position);
  }

  void complete() {
    position = duration;
    processingState = ProcessingState.completed;
    _emit();
  }

  @override
  Future<Duration?> setFilePath(
    String path, {
    Duration? initialPosition,
    bool preload = true,
    dynamic tag,
  }) async {
    paths.add(path);
    processingState = ProcessingState.ready;
    position = Duration.zero;
    _emit();
    return duration;
  }

  @override
  Future<void> play() async {
    playing = true;
    _emit();
  }

  @override
  Future<void> pause() async {
    playing = false;
    _emit();
  }

  @override
  Future<void> stop() async {
    playing = false;
    processingState = ProcessingState.idle;
    _emit();
  }

  @override
  Future<void> seek(Duration? position, {int? index}) async {
    this.position = position ?? Duration.zero;
    processingState = ProcessingState.ready;
    _emit();
  }

  @override
  Future<void> setSpeed(double speed) async => this.speed = speed;

  @override
  Future<void> setLoopMode(LoopMode mode) async => loopMode = mode;

  @override
  Future<void> dispose() async {
    await states.close();
    await events.close();
    await ticks.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> flush() => Future<void>.delayed(Duration.zero);

  test(
    'Playback resumes at the same position and restarts completed tracks',
    () async {
      final audio = _Audio();
      final playback = MusicPlayback(
        player: audio,
        loadFile: (url, {legacy = const []}) async => File('$url.mp3'),
      );
      addTearDown(playback.dispose);
      expect(playback.phase, MusicPhase.idle);
      await playback.select(_work, 'second');
      await flush();
      expect(playback.phase, MusicPhase.playing);
      await playback.seek(const Duration(seconds: 11));
      await playback.pause();
      expect(playback.phase, MusicPhase.paused);
      await playback.select(_work, 'second', toggle: false);
      await flush();
      expect(playback.position.inSeconds, 11);
      expect(audio.paths, ['second.mp3']);

      audio.complete();
      await flush();
      expect(playback.phase, MusicPhase.completed);
      expect(playback.canPause, isFalse);
      await playback.play();
      await flush();
      expect(playback.phase, MusicPhase.playing);
      expect(playback.position, Duration.zero);
      await playback.stop();
      expect(playback.phase, MusicPhase.idle);
      expect(playback.queue.value, isEmpty);
      expect(playback.mediaItem.value, isNull);
    },
  );

  test(
    'Late downloads cannot change a newer track or reopen a closed player',
    () async {
      final audio = _Audio();
      final download = Completer<File>();
      final playback = MusicPlayback(
        player: audio,
        loadFile:
            (url, {legacy = const []}) =>
                url == 'first'
                    ? download.future
                    : Future.value(File('second.mp3')),
      );
      addTearDown(playback.dispose);
      final opening = playback.select(_work, 'first');
      await flush();
      expect(playback.phase, MusicPhase.opening);
      await playback.select(_work, 'second');
      await flush();
      expect(playback.current?.url, 'second');
      await playback.stop();
      download.complete(File('first.mp3'));
      await opening;
      expect(audio.paths, ['second.mp3']);
      expect(playback.phase, MusicPhase.idle);
    },
  );

  test(
    'Queue stays inactive until play, then advances and can be cleared',
    () async {
      final audio = _Audio();
      final playback = MusicPlayback(
        player: audio,
        loadFile: (url, {legacy = const []}) async => File('$url.mp3'),
      );
      addTearDown(playback.dispose);
      final tracks = MusicLibraryRepository.tracksFor(_work).toList();
      expect(playback.enqueue(_work, tracks.first), isTrue);
      expect(playback.enqueue(_work, tracks.last), isTrue);
      expect(playback.enqueue(_work, tracks.first), isFalse);
      expect(audio.paths, isEmpty);
      await playback.play();
      await flush();
      await playback.setSpeed(0.9);
      await playback.toggleRepeat();
      expect(audio.speed, 0.9);
      expect(audio.loopMode, LoopMode.one);
      await playback.toggleRepeat();
      audio.complete();
      await flush();
      expect(playback.current?.url, 'second');
      expect(playback.phase, MusicPhase.playing);
      playback.clearQueue();
      expect(playback.canPrevious, isFalse);
      expect(playback.entries.single.url, 'second');
    },
  );

  testWidgets(
    'Tabs preserve search and playback while piano stays independent',
    (tester) async {
      await initializeDateFormatting('ru_RU');
      SharedPreferences.setMockInitialValues({
        MusicLibraryRepository.cacheKey: jsonEncode([_work]),
      });
      const piano = MethodChannel('accord/piano');
      const session = MethodChannel('com.ryanheise.audio_session');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(piano, (call) async => null);
      messenger.setMockMethodCallHandler(session, (call) async => null);
      addTearDown(() {
        messenger.setMockMethodCallHandler(piano, null);
        messenger.setMockMethodCallHandler(session, null);
      });
      final audio = _Audio();
      final playback = MusicPlayback(
        player: audio,
        loadFile: (url, {legacy = const []}) async => File('$url.mp3'),
      );
      addTearDown(playback.dispose);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: playback),
            ChangeNotifierProvider(create: (_) => ThemeProvider()),
            ChangeNotifierProvider(
              create:
                  (_) => ScheduleState(
                    readCache: () async => null,
                    fetch: () async => throw StateError('Offline'),
                  ),
            ),
            ChangeNotifierProvider(create: (_) => MusicLibraryRepository()),
            ChangeNotifierProvider(create: (_) => LibraryDownloads()),
            ChangeNotifierProvider(create: (_) => LibraryCollections()),
          ],
          child: const MaterialApp(home: MainNavigation()),
        ),
      );
      Finder tab(String label) =>
          find.widgetWithText(NavigationDestination, label);
      await tester.pumpAndSettle();
      await tester.tap(tab('Музыка'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Тестовое');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Тестовое произведение'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Первая запись'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(playback.phase, MusicPhase.playing);
      await tester.pumpAndSettle();
      await playback.seek(const Duration(seconds: 9));
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(tab('Расписание'));
      await tester.pumpAndSettle();
      expect(find.text('Первая запись'), findsOneWidget);
      await tester.tap(tab('Музыка'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Тестовое',
      );
      await tester.tap(tab('Ещё'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Пианино'));
      await tester.pumpAndSettle();
      expect(find.byType(PianoPage), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(playback.current?.url, 'first');
      expect(playback.position.inSeconds, 9);
      expect(audio.paths, ['first.mp3']);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
      await tester.tap(find.byTooltip('Закрыть плеер'));
      await tester.pumpAndSettle();
      expect(playback.phase, MusicPhase.idle);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Fullscreen PDF hides the controls while audio keeps playing', (
    tester,
  ) async {
    const pdf = MethodChannel('accord/pdf_pages');
    const session = MethodChannel('com.ryanheise.audio_session');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(pdf, (call) async {
      if (call.method != 'render') return null;
      return base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVQIHWP4z8DwHwAFgAI/ScL6aAAAAABJRU5ErkJggg==',
      );
    });
    messenger.setMockMethodCallHandler(session, (call) async => null);
    addTearDown(() {
      messenger.setMockMethodCallHandler(pdf, null);
      messenger.setMockMethodCallHandler(session, null);
    });
    final playback = MusicPlayback(
      player: _Audio(),
      loadFile: (url, {legacy = const []}) async => File('$url.mp3'),
    );
    addTearDown(playback.dispose);
    await playback.select(_work, 'second');
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: playback,
        child: MaterialApp(
          home: PDFViewerScreen.sequence(
            title: 'Папка',
            sequence: PdfSequence(const [
              PdfScore('Партитура', '/score.pdf', [1.4]),
            ]),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byTooltip('Закрыть плеер'), findsOneWidget);
    await tester.tap(find.byTooltip('Скрыть элементы управления'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Закрыть плеер'), findsNothing);
    expect(playback.phase, MusicPhase.playing);
    await tester.tap(find.byTooltip('Показать элементы управления'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Закрыть плеер'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
