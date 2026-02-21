import 'dart:io';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_piano_pro/flutter_piano_pro.dart';
import 'package:flutter_piano_pro/note_model.dart';
import 'package:flutter_piano_pro/note_names.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PianoPage extends StatefulWidget {
  const PianoPage({super.key});

  @override
  State<PianoPage> createState() => _PianoPageState();
}

class _PianoPageState extends State<PianoPage> {
  // ---------------- UI настройки ----------------
  double width = 4500;
  double buttonWidthRatio = 2;
  double height = 250;
  NoteType noteType = NoteType.english;
  bool showNames = true;
  bool showOctaveNumbers = true;
  double volume = 1.0;

  // ---------------- Аудио ----------------
  static const int _visibleNoteCount = 24; // строго 24 видимых ноты
  late final List<AudioPlayer> _playerPool;
  final Map<int, String> _preloadedFilePaths = {};

  bool _isLoading = false;
  bool _soundsReady = false;
  int _loadedCount = 0;
  String? _loadError;
  // NoteModel? _lastTouchedNote;
  Set<int> _playedMidiNotesInCurrentGesture = {};

  // ---------------- Скролл и видимость ----------------
  int _firstNote = 0; // индекс первой ноты в 50-нотной последовательности
  final ScrollController _scrollController = ScrollController();

  // ---------------- Init ----------------
  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_updateVisibleRange);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    _initEverything();
  }

  void _updateVisibleRange() {
    if (!_scrollController.hasClients || _isLoading || !_soundsReady) return;

    final oldFirstNote = _firstNote;
    int countWigth = (52 * _scrollController.offset / width).floor();
    debugPrint('✅ countWigth (${countWigth})');
    _firstNote = countWigth + ((countWigth) ~/ 7) * 5;
    debugPrint('✅ _firstNote+oktave (${_firstNote})');
    if (((countWigth) % 7) < 2) {
      _firstNote += (countWigth) % 7;
    } else {
      if (((countWigth) % 7) < 5) {
        _firstNote += (countWigth) % 7 - 1;
      } else {
        _firstNote += (countWigth) % 7 - 2;
      }
    }
    debugPrint('✅ _firstNote (${_firstNote})');
    if (_firstNote != oldFirstNote) {
      // stopAllNotes();
      _preloadVisibleNotes();
    }
  }

  Future<void> _initEverything() async {
    setState(() => _isLoading = true);
    await _loadSettings();
    await _initAudioSession();
    await _prepareSoundsOnce();
    if (!kIsWeb) {
      await _initPlayerPool();
      _preloadVisibleNotes();
    }
    setState(() {
      _isLoading = false;
      _soundsReady = true;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(900);
      }
    });
  }

  Future<void> _initAudioSession() async {
    if (kIsWeb) return;
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
    } catch (e) {
      debugPrint('AudioSession configure failed: $e');
    }
  }

  Future<void> _prepareSoundsOnce() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final already = prefs.getBool('piano_sounds_prepared') ?? false;

      final appDir = await getApplicationDocumentsDirectory();
      final pianoDir = Directory('${appDir.path}/piano_sounds');
      if (!await pianoDir.exists()) {
        await pianoDir.create(recursive: true);
      }

      if (already) {
        for (int midi = 21; midi <= 108; midi++) {
          final file = File('${pianoDir.path}/midi_$midi.mp3');
          if (await file.exists()) {
            _preloadedFilePaths[midi] = file.path;
          }
        }
        debugPrint(
          '✅ Звуки найдены в постоянном кэше (${_preloadedFilePaths.length})',
        );
        return;
      }

      for (int midi = 21; midi <= 108; midi++) {
        final assetPath = 'assets/sounds/midi_$midi.mp3';
        try {
          final bytes = await rootBundle.load(assetPath);
          final file = File('${pianoDir.path}/midi_$midi.mp3');
          await file.writeAsBytes(bytes.buffer.asUint8List());
          _preloadedFilePaths[midi] = file.path;
          _loadedCount = midi - 20;
          if (mounted) setState(() {});
        } catch (e) {
          debugPrint('❌ Ошибка: midi_$midi.mp3 не найден');
          _loadError = 'Ошибка: midi_$midi.mp3 не найден';
        }
      }

      await prefs.setBool('piano_sounds_prepared', true);
      debugPrint('✅ Все звуки сохранены в постоянный кэш');
    } catch (e) {
      _loadError = 'Ошибка подготовки звуков: $e';
    }
  }

  Future<void> _initPlayerPool() async {
    _playerPool = List.generate(_visibleNoteCount, (i) => AudioPlayer());
    for (final player in _playerPool) {
      try {
        if (Platform.isAndroid) {
          await player.setAndroidAudioAttributes(
            const AndroidAudioAttributes(
              contentType: AndroidAudioContentType.music,
              usage: AndroidAudioUsage.media,
            ),
          );
        }
        await player.setVolume(volume);
      } catch (e) {
        debugPrint('Audio setup failed: $e');
      }
    }
    debugPrint('✅ Создан пул из $_visibleNoteCount плееров');
  }

  void _preloadVisibleNotes() {
    if (kIsWeb) return;

    final startMidi = 21 + _firstNote;
    for (int i = 0; i < _visibleNoteCount; i++) {
      final midi = startMidi + i;
      if (midi > 108) break;

      final path = _preloadedFilePaths[midi];
      if (path != null) {
        // Загружаем фоново — без await
        _playerPool[i].setFilePath(path);
      }
    }
  }

  void playNote(NoteModel? note, int tapId) {
    if (kIsWeb || !_soundsReady || _isLoading || note?.midiNoteNumber == null)
      return;

    final midi = note!.midiNoteNumber!;
    final startMidi = 21 + _firstNote;
    final index = midi - startMidi;

    // Проверяем, что нота в текущем окне
    if (index < 0 || index >= _visibleNoteCount) return;

    final player = _playerPool[index];
    player.seek(Duration.zero);
    player.setVolume(volume);
    player.play(); // fire-and-forget, без await!
  }

  Future<void> stopAllNotes() async {
    if (kIsWeb) return;
    for (final p in _playerPool) {
      try {
        await p.stop();
      } catch (_) {}
    }
  }

  // ---------------- Настройки ----------------
  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('width', width); // ограничим разумные пределы
    await prefs.setDouble('buttonWidthRatio', buttonWidthRatio);
    await prefs.setDouble('height', height);
    await prefs.setInt('noteType', noteType.index);
    await prefs.setBool('showNames', showNames);
    await prefs.setBool('showOctaveNumbers', showOctaveNumbers);
    await prefs.setDouble('volume', volume);
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final screenWidth =
        MediaQueryData.fromWindow(WidgetsBinding.instance.window).size.width;
    final minW = screenWidth * 3.85;
    final maxW = screenWidth * 7.14;
    double loadedWidth = prefs.getDouble('width') ?? minW;
    loadedWidth = loadedWidth.toDouble();

    setState(() {
      width = loadedWidth;
      buttonWidthRatio = prefs.getDouble('buttonWidthRatio') ?? 2;
      height = prefs.getDouble('height') ?? 250;
      noteType = NoteType.values[prefs.getInt('noteType') ?? 0];
      showNames = prefs.getBool('showNames') ?? true;
      showOctaveNumbers = prefs.getBool('showOctaveNumbers') ?? true;
      volume = prefs.getDouble('volume') ?? 1.0;
    });
  }

  // ---------------- UI ----------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('🎹 Виртуальное пианино'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () async {
            await stopAllNotes();
            if (mounted) Navigator.pop(context);
          },
        ),
        actions: [
          Builder(
            builder:
                (ctx) => IconButton(
                  icon: const Icon(Icons.settings),
                  onPressed: () => Scaffold.of(ctx).openDrawer(),
                ),
          ),
        ],
      ),
      drawer: _buildDrawer(context),
      body: Stack(
        children: [
          if (!_isLoading)
            Column(
              children: [
                Expanded(
                  child: Scrollbar(
                    controller: _scrollController,
                    thumbVisibility: true,
                    child: PianoPro(
                      scrollController: _scrollController,
                      noteCount: 52,
                      firstNoteIndex: 5,
                      firstOctave: 0,
                      showNames: showNames,
                      showOctave: showOctaveNumbers,
                      noteType: noteType,
                      expand: false,
                      whiteWidth: width,
                      whiteHeight: height,
                      blackWidthRatio: buttonWidthRatio,
                      onTapDown: (note, tapId) {
                        // _playedMidiNotesInCurrentGesture
                        //     .clear(); // начинаем новое касание
                        if (note != null) {
                          _playedMidiNotesInCurrentGesture.add(
                            note.midiNoteNumber!,
                          );
                          playNote(note, tapId);
                        }
                        // _lastTouchedNote = note;
                        // playNote(note, tapId);
                      },
                      onTapUpdate: (note, tapId) {
                        if (note?.midiNoteNumber != null) {
                          final midi = note!.midiNoteNumber!;
                          // Проигрываем ТОЛЬКО если нота ещё не звучала в этом жесте
                          if (!_playedMidiNotesInCurrentGesture.contains(
                            midi,
                          )) {
                            _playedMidiNotesInCurrentGesture.add(midi);
                            playNote(note, tapId);
                          }
                        }
                        // if (note?.midiNoteNumber !=
                        //     _lastTouchedNote?.midiNoteNumber) {
                        //   _lastTouchedNote = note;
                        //   playNote(note, tapId);
                        // }
                      },
                      onTapUp: (_) {
                        _playedMidiNotesInCurrentGesture
                            .clear(); // завершаем жест
                        // _lastTouchedNote = null;
                      },
                    ),
                  ),
                ),
              ],
            ),
          if (_isLoading)
            Container(
              color: Colors.black54,
              child: const Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }

  Drawer _buildDrawer(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final minW = screenWidth * 3.85;
    final maxW = screenWidth * 7.14;

    return Drawer(
      child: ListView(
        children: [
          const DrawerHeader(
            child: Text('⚙️ Настройки', style: TextStyle(fontSize: 20)),
          ),
          _dropdownTile(),
          _sliderTile('Высота клавиш', height, 150, 300, 27, (v) {
            setState(() => height = v);
            _saveSettings();
          }, '${height.toStringAsFixed(0)}'),
          _sliderTile(
            'Ширина клавиатуры',
            width,
            minW,
            maxW,
            (maxW).round(),
            (v) {
              setState(() => width = v);
              _saveSettings();
              _updateVisibleRange(); // важно!
              final screenWidth = MediaQuery.of(context).size.width;
              int _countNote = (((screenWidth * 52 / width) + 1) * 1.7).round();
              _saveSettings();
              debugPrint(
                '🔄 width:  $width, '
                '_countNote:  $_countNote '
                '(screenWidth: $screenWidth)',
              );
            },
            '${(screenWidth * 52 / width * 1.6).toStringAsFixed(0)}шт',
          ),
          _sliderTile(
            'Ширина чёрных клавиш',
            4 - buttonWidthRatio,
            1,
            3,
            40,
            (v) {
              setState(() => buttonWidthRatio = 4 - v);
              _saveSettings();
            },
            '${(4 - buttonWidthRatio).toStringAsFixed(2)}x',
          ),
          _sliderTile('Громкость', volume, 0.0, 1.0, 10, (v) {
            setState(() => volume = v);
            if (!kIsWeb) {
              for (final p in _playerPool) {
                p.setVolume(volume); // без await
              }
            }
            _saveSettings();
          }, '${(volume * 100).round()}%'),
          SwitchListTile(
            title: const Text('Показывать названия'),
            value: showNames,
            onChanged: (v) {
              setState(() => showNames = v);
              _saveSettings();
            },
          ),
          SwitchListTile(
            title: const Text('Показывать октавы'),
            value: showOctaveNumbers,
            onChanged: (v) {
              setState(() => showOctaveNumbers = v);
              _saveSettings();
            },
          ),
        ],
      ),
    );
  }

  Widget _dropdownTile() {
    return ListTile(
      title: const Text('Название нот'),
      subtitle: Center(
        child: DropdownButton<NoteType>(
          value: noteType,
          items:
              NoteType.values
                  .map(
                    (t) => DropdownMenuItem(
                      value: t,
                      child: Text(t.notes.toString()),
                    ),
                  )
                  .toList(),
          onChanged: (v) {
            setState(() => noteType = v!);
            _saveSettings();
          },
        ),
      ),
    );
  }

  Widget _sliderTile(
    String title,
    double value,
    double min,
    double max,
    int divisions,
    ValueChanged<double> onChanged,
    String label,
  ) {
    return ListTile(
      title: Text(title),
      subtitle: Slider(
        value: value,
        min: min,
        max: max,
        divisions: divisions,
        label: label,
        onChanged: onChanged,
      ),
    );
  }

  @override
  void dispose() {
    _scrollController.removeListener(_updateVisibleRange);
    if (!kIsWeb) {
      stopAllNotes();
      for (final p in _playerPool) {
        p.dispose();
      }
    }
    _scrollController.dispose();
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }
}
