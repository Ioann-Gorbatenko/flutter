import 'help_screen.dart';
import 'dart:async';
import 'dart:io';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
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
  static const _initialOffset = 900.0;
  static const _androidPiano = MethodChannel('accord/piano');
  bool get _usesSoundPool =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  final List<AudioPlayer> _playerPool = [];
  final Map<int, String> _preloadedFilePaths = {};

  bool _isLoading = false;
  bool _soundsReady = false;
  String? _loadError;
  // NoteModel? _lastTouchedNote;
  final Map<int, int> _notesByPointer = {};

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
    if (_usesSoundPool ||
        !_scrollController.hasClients ||
        _isLoading ||
        !_soundsReady)
      return;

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
      _preloadVisibleNotes();
    }
  }

  Future<void> _initEverything() async {
    setState(() => _isLoading = true);
    try {
      await _loadSettings();
      if (!mounted) return;
      if (_usesSoundPool) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _moveToInitialKeys(),
        );
        final viewport = MediaQuery.sizeOf(context).width;
        final center = (_initialOffset + viewport / 2).clamp(0, width);
        final centerMidi = 21 + (87 * center / width).round();
        await _androidPiano.invokeMethod<void>('prepare', {
          'centerMidi': centerMidi,
        });
      } else if (!kIsWeb) {
        await _initAudioSession();
        if (!mounted) return;
        await _prepareSoundsOnce();
        if (!mounted) return;
        await _initPlayerPool();
        if (!mounted) return;
        _preloadVisibleNotes();
      }
    } catch (error) {
      debugPrint('Piano initialization failed: $error');
      _loadError =
          'Не удалось подготовить звуки. Закройте пианино и откройте его снова.';
    }
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _soundsReady = _loadError == null;
    });
    if (!_usesSoundPool) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _moveToInitialKeys());
    }
  }

  void _moveToInitialKeys() {
    if (!mounted || !_scrollController.hasClients) return;
    _scrollController.jumpTo(
      _initialOffset
          .clamp(0, _scrollController.position.maxScrollExtent)
          .toDouble(),
    );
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
    final appDir = await getApplicationDocumentsDirectory();
    final directory = Directory('${appDir.path}/piano_sounds');
    await directory.create(recursive: true);
    for (var midi = 21; midi <= 108 && mounted; midi++) {
      final file = File('${directory.path}/midi_$midi.mp3');
      if (!await file.exists()) {
        final bytes = await rootBundle.load('assets/sounds/midi_$midi.mp3');
        final temporary = File('${file.path}.tmp');
        try {
          await temporary.writeAsBytes(
            bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
          );
          await temporary.rename(file.path);
        } finally {
          if (await temporary.exists()) await temporary.delete();
        }
      }
      _preloadedFilePaths[midi] = file.path;
    }
  }

  Future<void> _initPlayerPool() async {
    for (var index = 0; index < _visibleNoteCount && mounted; index++) {
      final player = AudioPlayer();
      _playerPool.add(player);
      await player.setVolume(volume);
    }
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

  void playNote(NoteModel? note, int pointer) {
    if (kIsWeb || note?.midiNoteNumber == null) return;
    if (!_usesSoundPool && !_soundsReady) return;

    final midi = note!.midiNoteNumber;
    if (_usesSoundPool) {
      unawaited(
        _callAndroidPiano('play', {
          'midi': midi,
          'pointer': pointer,
          'volume': volume,
        }),
      );
      return;
    }
    final startMidi = 21 + _firstNote;
    final index = midi - startMidi;

    // Проверяем, что нота в текущем окне
    if (index < 0 || index >= _visibleNoteCount) return;

    final player = _playerPool[index];
    player.seek(Duration.zero);
    player.setVolume(volume);
    player.play(); // fire-and-forget, без await!
  }

  Future<void> _callAndroidPiano(
    String method, [
    Map<String, Object>? arguments,
  ]) async {
    try {
      await _androidPiano.invokeMethod<void>(method, arguments);
    } on PlatformException catch (error) {
      debugPrint('Piano $method failed: $error');
    }
  }

  void _handlePointerNote(NoteModel? note, int pointer) {
    final midi = note?.midiNoteNumber;
    if (midi == null) {
      _releasePointer(pointer);
    } else if (_notesByPointer[pointer] != midi) {
      setState(() => _notesByPointer[pointer] = midi);
      playNote(note, pointer);
    }
  }

  void _releasePointer(int pointer) {
    if (_notesByPointer.containsKey(pointer)) {
      setState(() => _notesByPointer.remove(pointer));
      if (_usesSoundPool) {
        unawaited(_callAndroidPiano('releasePointer', {'pointer': pointer}));
      }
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
    if (!mounted) return;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final minW = screenWidth * 3.85;
    final maxW = screenWidth * 7.14;
    double loadedWidth = prefs.getDouble('width') ?? minW;
    loadedWidth = loadedWidth.clamp(minW, maxW).toDouble();
    if (!mounted) return;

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
        actions: [
          const HelpButton(HelpTopic.piano),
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
          if (_soundsReady || (_usesSoundPool && _loadError == null))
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
                      onTapDown: _handlePointerNote,
                      onTapUpdate: _handlePointerNote,
                      onTapUp: _releasePointer,
                      buttonColors: {
                        for (final midi in _notesByPointer.values)
                          midi: const Color(0xFF8C8C8C),
                      },
                    ),
                  ),
                ),
              ],
            ),
          if (!_isLoading && _loadError != null)
            Center(child: Text(_loadError!, textAlign: TextAlign.center)),
          if (_isLoading && _usesSoundPool)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: LinearProgressIndicator(
                  semanticsLabel: 'Подготавливаем звуки пианино',
                ),
              ),
            )
          else if (_isLoading)
            const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('Подготавливаем звуки пианино…'),
                ],
              ),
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
        padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 8),
        children: [
          ListTile(
            dense: true,
            leading: const Icon(Icons.settings_outlined),
            title: Text(
              'Настройки',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          _dropdownTile(),
          _sliderTile('Высота клавиш', height, 150, 300, 27, (v) {
            setState(() => height = v);
            _saveSettings();
          }, '${height.toStringAsFixed(0)}'),
          _sliderTile(
            'Ширина клавиатуры',
            width.clamp(minW, maxW).toDouble(),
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
      if (_usesSoundPool) unawaited(_callAndroidPiano('close'));
      for (final p in _playerPool) {
        p.dispose();
      }
    }
    _scrollController.dispose();
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }
}
