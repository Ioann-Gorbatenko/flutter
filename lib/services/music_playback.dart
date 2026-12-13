import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import 'audio_cache_service.dart';
import 'music_library_repository.dart';
import 'user_error_message.dart';

const musicArtwork = 'android/app/src/main/res/mipmap-xxxhdpi/icon_app_hor.png';

enum MusicPhase { idle, opening, buffering, playing, paused, completed, error }

const musicSpeeds = [0.5, 0.75, 0.9, 1.0, 1.1, 1.25, 1.5];

class MusicQueueEntry {
  const MusicQueueEntry(this.work, this.track);

  final Map<String, dynamic> work;
  final Map<String, dynamic> track;

  String get url => (track['url'] as String).trim();
  String get title => work['title']?.toString() ?? 'Произведение';
  String get trackTitle => track['title']?.toString() ?? 'Аудиозапись';

  bool matches(Map<String, dynamic> item, String url) =>
      this.url == url.trim() &&
      work['id'] == item['id'] &&
      work['title'] == item['title'] &&
      work['pdfUrl'] == item['pdfUrl'];
}

class MusicPlayback extends BaseAudioHandler with SeekHandler, ChangeNotifier {
  MusicPlayback({
    AudioPlayer? player,
    this.loadFile = AudioCacheService.getAudioFile,
  }) : _player =
           player ??
           AudioPlayer(
             handleInterruptions: false,
             handleAudioSessionActivation: false,
           ) {
    _subscriptions.addAll([
      _player.playerStateStream.listen((state) {
        if (_ready &&
            _wantPlay &&
            state.processingState == ProcessingState.completed) {
          _wantPlay = false;
          if (canNext) {
            unawaited(skipToNext());
            return;
          }
          unawaited(pause());
          return;
        }
        _publish();
      }),
      _player.playbackEventStream.listen(
        (_) => _publish(),
        onError: (Object error, StackTrace stack) {
          if (_ready) _fail(error);
        },
      ),
    ]);
  }

  static Future<MusicPlayback> initialize() async {
    final playback = MusicPlayback();
    if (Platform.isAndroid) {
      await AudioService.init(
        builder: () => playback,
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'accord.music',
          androidNotificationChannelName: 'Воспроизведение музыки',
          androidNotificationIcon: 'mipmap/icon_app_hor',
          androidStopForegroundOnPause: false,
        ),
      );
    }
    return playback;
  }

  final AudioPlayer _player;
  final Future<File> Function(String, {List<String> legacy}) loadFile;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  Future<AudioSession>? _session;
  Future<Uri?>? _artwork;
  Uri? _artworkUri;
  Future<void> _sourceOperations = Future.value();
  int _request = 0;
  int _index = 0;
  bool _ready = false;
  bool _opening = false;
  bool _wantPlay = false;
  bool _disposed = false;
  List<MusicQueueEntry> _entries = const [];
  String? errorMessage;

  MusicQueueEntry? get current => _entries.isEmpty ? null : _entries[_index];
  Map<String, dynamic>? get work => current?.work;
  String get title => current?.title ?? 'Произведение';
  String get trackTitle => current?.trackTitle ?? 'Аудиозапись';
  List<MusicQueueEntry> get entries => List.unmodifiable(_entries);
  int get currentIndex => _index;
  bool get canPrevious => _index > 0;
  bool get canNext => _index + 1 < _entries.length;
  bool get canPause => _wantPlay;
  bool get hasLoadedTrack => _ready;
  double get speed => _player.speed;
  bool get repeats => _player.loopMode == LoopMode.one;
  Duration get duration =>
      _ready ? _player.duration ?? Duration.zero : Duration.zero;
  Duration get position => _ready ? _player.position : Duration.zero;
  Stream<Duration> get positions => _player.positionStream;

  MusicPhase get phase {
    if (current == null) return MusicPhase.idle;
    if (errorMessage != null) return MusicPhase.error;
    if (_opening) return MusicPhase.opening;
    if (!_ready) return MusicPhase.paused;
    return switch (_player.processingState) {
      ProcessingState.loading ||
      ProcessingState.buffering => MusicPhase.buffering,
      ProcessingState.completed => MusicPhase.completed,
      _ => _player.playing ? MusicPhase.playing : MusicPhase.paused,
    };
  }

  Future<AudioSession> _prepareSession() async {
    final session = await AudioSession.instance;
    await session.configure(
      const AudioSessionConfiguration.music().copyWith(
        androidWillPauseWhenDucked: true,
      ),
    );
    if (!_disposed) {
      _subscriptions.addAll([
        session.becomingNoisyEventStream.listen((_) => pause()),
        session.interruptionEventStream.listen((event) {
          if (event.begin) pause();
        }),
      ]);
    }
    return session;
  }

  Future<Uri?> _loadArtwork() async {
    if (!Platform.isAndroid) return null;
    try {
      final directory = await getTemporaryDirectory();
      final file = File('${directory.path}/accord-music-artwork.png');
      final bytes = await rootBundle.load(musicArtwork);
      await file.writeAsBytes(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );
      return file.uri;
    } catch (error) {
      debugPrint('Could not load music artwork: $error');
      return null;
    }
  }

  bool isSelected(Map<String, dynamic> item, String url) =>
      current?.matches(item, url) ?? false;

  Future<void> select(
    Map<String, dynamic> item,
    String url, {
    bool toggle = true,
  }) async {
    if (isSelected(item, url) && errorMessage == null) {
      if (toggle && canPause) {
        await pause();
      } else if (!canPause) {
        await play();
      }
      return;
    }
    var index = _entries.indexWhere((entry) => entry.matches(item, url));
    if (index < 0) {
      final entries =
          MusicLibraryRepository.tracksFor(
            item,
          ).map((track) => MusicQueueEntry(item, track)).toList();
      index = entries.indexWhere((entry) => entry.matches(item, url));
      if (index < 0) return;
      _entries = entries;
    }
    await _open(index);
  }

  bool enqueue(Map<String, dynamic> work, Map<String, dynamic> track) {
    final entry = MusicQueueEntry(work, track);
    if (_entries.any((other) => other.matches(work, entry.url))) return false;
    _entries = [..._entries, entry];
    _publishMetadata();
    _publish();
    return true;
  }

  void clearQueue() {
    final entry = current;
    if (entry == null) return;
    _entries = [entry];
    _index = 0;
    _publishMetadata();
    _publish();
  }

  Future<void> _serialize(Future<void> Function() action) {
    final operation = _sourceOperations.then((_) => action());
    _sourceOperations = operation.then<void>((_) {}, onError: (Object _) {});
    return operation;
  }

  Future<void> _open(int index) async {
    final request = ++_request;
    _index = index;
    final entry = current!;
    final legacy = AudioCacheService.legacyNames(
      work?['id'],
      work?['title'],
      entry.track['id'],
    );
    _ready = false;
    _opening = true;
    _wantPlay = true;
    errorMessage = null;
    _publishMetadata();
    _publish();
    try {
      await _serialize(() async {
        if (request == _request) await _player.stop();
      });
      if (request != _request) return;
      final file = await loadFile(entry.url, legacy: legacy);
      if (request != _request) return;
      try {
        await (_session ??= _prepareSession());
      } catch (_) {
        _session = null;
        rethrow;
      }
      await _serialize(() async {
        if (request != _request) return;
        await _player.setFilePath(file.path);
        if (request != _request) return;
        _ready = true;
        _opening = false;
        _publishMetadata();
        _publish();
        if (_wantPlay) _start(request);
      });
      unawaited(
        (_artwork ??= _loadArtwork()).then((art) {
          _artworkUri = art;
          if (request == _request && art != null) _publishMetadata();
        }),
      );
    } catch (error) {
      if (request == _request) _fail(error);
    }
  }

  void _start(int request) {
    unawaited(
      _runControl(request, () async {
        if (!_wantPlay || !_ready) return;
        final session = await _session!;
        final hasFocus = await session.setActive(true);
        if (request != _request || !_wantPlay) return;
        if (!hasFocus) {
          _wantPlay = false;
          _publish();
          return;
        }
        if (_player.processingState == ProcessingState.completed) {
          await _player.seek(Duration.zero);
        }
        if (request != _request || !_wantPlay) return;
        unawaited(
          _player.play().onError((error, stack) {
            if (request == _request) {
              _fail(error ?? StateError('Playback failed'));
            }
          }),
        );
      }),
    );
  }

  Future<void> _runControl(int request, Future<void> Function() action) async {
    try {
      await _serialize(() async {
        if (request == _request) await action();
      });
    } catch (error) {
      if (request == _request) _fail(error);
    }
  }

  void _fail(Object error) {
    _wantPlay = false;
    _opening = false;
    errorMessage = userErrorMessage(error, 'Не удалось воспроизвести запись');
    _publish();
  }

  @override
  Future<void> play() async {
    if (current == null) return;
    if (errorMessage != null || (!_ready && !_opening)) return _open(_index);
    _wantPlay = true;
    _publish();
    if (_ready) _start(_request);
  }

  @override
  Future<void> pause() async {
    if (current == null) return;
    _wantPlay = false;
    _publish();
    if (_ready) {
      await _runControl(_request, () async {
        await _player.pause();
        if (!_wantPlay) await (await _session!).setActive(false);
      });
    }
  }

  @override
  Future<void> stop() async {
    final request = ++_request;
    _entries = const [];
    _index = 0;
    _ready = false;
    _wantPlay = false;
    _opening = false;
    errorMessage = null;
    mediaItem.add(null);
    queue.add(const []);
    _publish();
    await _runControl(request, () async {
      await _player.stop();
      final session = await _session;
      await session?.setActive(false);
    });
  }

  @override
  Future<void> seek(Duration position) async {
    if (_ready) {
      final clamped = position.inMicroseconds.clamp(0, duration.inMicroseconds);
      await _runControl(_request, () async {
        await _player.seek(Duration(microseconds: clamped));
        _publish();
      });
    }
  }

  Future<void> skipSeconds(int seconds) =>
      seek(position + Duration(seconds: seconds));

  @override
  Future<void> setSpeed(double speed) async {
    if (!musicSpeeds.contains(speed)) return;
    await _runControl(_request, () async {
      await _player.setSpeed(speed);
      _publish();
    });
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    await _runControl(_request, () async {
      await _player.setLoopMode(
        repeatMode == AudioServiceRepeatMode.one ? LoopMode.one : LoopMode.off,
      );
      _publish();
    });
  }

  Future<void> toggleRepeat() => setRepeatMode(
    repeats ? AudioServiceRepeatMode.none : AudioServiceRepeatMode.one,
  );

  @override
  Future<void> skipToNext() async {
    if (canNext) await _open(_index + 1);
  }

  @override
  Future<void> skipToPrevious() async {
    if (canPrevious) await _open(_index - 1);
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index >= 0 && index < _entries.length) {
      if (index == _index) {
        await play();
      } else {
        await _open(index);
      }
    }
  }

  void _publishMetadata() {
    final items = [
      for (final (index, entry) in _entries.indexed)
        MediaItem(
          id: '$index:${entry.url}',
          title: entry.trackTitle,
          album: entry.title,
          artist: entry.title,
          artUri: _artworkUri,
          duration: index == _index && _ready ? duration : null,
        ),
    ];
    queue.add(items);
    mediaItem.add(items[_index]);
  }

  void _publish() {
    if (_disposed) return;
    final phase = this.phase;
    final controls = [
      if (canPrevious) MediaControl.skipToPrevious,
      if (phase != MusicPhase.idle)
        _wantPlay ? MediaControl.pause : MediaControl.play,
      if (canNext) MediaControl.skipToNext,
      if (phase != MusicPhase.idle) MediaControl.stop,
    ];
    playbackState.add(
      PlaybackState(
        controls: controls,
        androidCompactActionIndices: List.generate(
          (controls.length - 1).clamp(0, 3),
          (index) => index,
        ),
        systemActions: _ready ? const {MediaAction.seek} : const {},
        processingState: switch (phase) {
          MusicPhase.idle => AudioProcessingState.idle,
          MusicPhase.opening => AudioProcessingState.loading,
          MusicPhase.buffering => AudioProcessingState.buffering,
          MusicPhase.completed => AudioProcessingState.completed,
          MusicPhase.error => AudioProcessingState.error,
          _ => AudioProcessingState.ready,
        },
        playing: _wantPlay && _ready && _player.playing,
        updatePosition: position,
        bufferedPosition: _ready ? _player.bufferedPosition : Duration.zero,
        queueIndex: current == null ? null : _index,
        speed: speed,
        repeatMode:
            repeats ? AudioServiceRepeatMode.one : AudioServiceRepeatMode.none,
        errorCode: phase == MusicPhase.error ? 1 : null,
        errorMessage: errorMessage,
      ),
    );
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _request++;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(_sourceOperations.whenComplete(_player.dispose));
    super.dispose();
  }
}
