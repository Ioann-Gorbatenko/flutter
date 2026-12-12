import '../services/user_error_message.dart';
import '../services/catalog_availability.dart';
// lib/screens/pdf_viewer_screen.dart
import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:just_audio/just_audio.dart';
import 'package:flutter_application_1/services/audio_cache_service.dart';
import 'package:flutter_application_1/screens/music_selector_screen.dart';

/// Экран просмотра PDF нот с возможностью выбора музыки через свайп
/// Поддерживает мини-плеер для воспроизведения выбранного трека
class PDFViewerScreen extends StatefulWidget {
  final String pdfPath;
  final String title;
  final Object? itemId;
  final List<Map<String, dynamic>> audioTracks;

  const PDFViewerScreen({
    required this.pdfPath,
    required this.title,
    required this.audioTracks,
    this.itemId,
  });

  @override
  _PDFViewerScreenState createState() => _PDFViewerScreenState();
}

class _PDFViewerScreenState extends State<PDFViewerScreen> {
  // Аудио плеер
  double _edgeSwipeStartX = 0;
  late AudioPlayer _audioPlayer;
  StreamSubscription<Duration>? _positionSubscription;

  // Состояние плеера
  Map<String, dynamic>? _selectedTrack;
  bool _isPlaying = false;
  bool _isBuffering = false;
  bool _isOpeningTrack = false;
  bool get _trackBusy => _isOpeningTrack || _isBuffering;
  bool _showMiniPlayer = false;
  bool _pdfFailed = false;

  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  // Для детектирования повторного выбора трека
  String? _currentTrackId;

  @override
  void initState() {
    super.initState();
    _audioPlayer = AudioPlayer();
    _setupPlayerListeners();
  }

  void _setupPlayerListeners() {
    // Слушаем состояние воспроизведения
    _audioPlayer.playerStateStream.listen((state) {
      if (mounted) {
        setState(() {
          _isPlaying = state.playing;
          _isBuffering = state.processingState == ProcessingState.buffering;
        });
      }
    });

    // Слушаем текущую позицию
    _audioPlayer.positionStream.listen((position) {
      if (mounted) {
        setState(() => _position = position);
      }
    });

    // Слушаем общую длительность
    _audioPlayer.durationStream.listen((duration) {
      if (mounted) {
        setState(() => _duration = duration ?? Duration.zero);
      }
    });

    // Обработка ошибок
    _audioPlayer.playbackEventStream.listen(
      (event) {},
      onError: (error, stackTrace) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                userErrorMessage(error, 'Не удалось воспроизвести запись'),
              ),
              backgroundColor: Colors.red,
              duration: Duration(seconds: 3),
            ),
          );
          _resetPlayer();
        }
      },
    );
  }

  /// Загружает и воспроизводит выбранный трек
  Future<void> _loadAndPlayTrack(Map<String, dynamic> track) async {
    if (_isOpeningTrack) return;
    final trackUrl = (track['url'] as String?)?.trim() ?? '';
    final trackId = trackUrl;

    // Проверка: если выбран тот же трек и плеер свёрнут — просто разворачиваем
    if (_currentTrackId == trackId && !_showMiniPlayer) {
      setState(() => _showMiniPlayer = true);
      return;
    }

    // Если тот же трек и плеер развёрнут — переключаем паузу/воспроизведение
    if (_currentTrackId == trackId && _showMiniPlayer) {
      _playPause();
      return;
    }

    final wasPlaying = _isPlaying;
    setState(() {
      _isOpeningTrack = true;
      _selectedTrack = track;
      _currentTrackId = trackId;
      // Показываем мини-плеер СРАЗУ, до загрузки аудио
      _showMiniPlayer = true;
    });

    try {
      if (wasPlaying) await _audioPlayer.pause();
      _positionSubscription?.cancel();
      final file = await AudioCacheService.getAudioFile(
        trackUrl,
        legacy: AudioCacheService.legacyNames(
          widget.itemId,
          widget.title,
          track['id'],
        ),
      );
      if (!mounted) return;
      await _audioPlayer.setFilePath(file.path);
      if (!mounted) return;
      setState(() => _isOpeningTrack = false);
      await _audioPlayer.play();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(userErrorMessage(e, 'Не удалось загрузить запись')),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 3),
          ),
        );
        _resetPlayer();
      }
    }
  }

  /// Сбрасывает состояние плеера
  void _resetPlayer() {
    setState(() {
      _selectedTrack = null;
      _currentTrackId = null;
      _showMiniPlayer = false;
      _isPlaying = false;
      _isBuffering = false;
      _isOpeningTrack = false;
      _position = Duration.zero;
      _duration = Duration.zero;
    });
  }

  /// Переключает воспроизведение/паузу
  void _playPause() async {
    if (_audioPlayer.playing) {
      await _audioPlayer.pause();
    } else {
      await _audioPlayer.play();
    }
  }

  /// Перематывает на указанную позицию
  void _seekTo(Duration position) async {
    await _audioPlayer.seek(position);
  }

  /// Открывает экран выбора музыки
  Future<void> _openMusicSelector() async {
    var offline = const CatalogAvailability();
    try {
      offline = await CatalogAvailability.read();
    } catch (error) {
      debugPrint('Could not scan offline files: $error');
    }
    if (!mounted) return;
    // Используем CupertinoPageRoute для гарантии работы свайпа "назад"
    final selectedTrack = await Navigator.push(
      context,
      CupertinoPageRoute(
        // ← Гарантирует работу свайпа возврата
        builder:
            (context) => MusicSelectorScreen(
              tracks: widget.audioTracks,
              noteTitle: widget.title,
              noteId: widget.itemId,
              offline: offline,
            ),
      ),
    );

    // Если трек выбран — загружаем и воспроизводим
    if (mounted && selectedTrack != null) {
      await _loadAndPlayTrack(selectedTrack);
    }
  }

  /// Строит мини-плеер внизу экрана
  Widget _buildMiniPlayer() {
    if (!_showMiniPlayer || _selectedTrack == null) return SizedBox();

    final trackTitle = _selectedTrack!['title'] as String? ?? 'Аудиодорожка';
    final trackType = _selectedTrack!['type'] as String? ?? '';

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        boxShadow: [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 12,
            offset: Offset(0, -3),
          ),
        ],
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Верхняя часть с кнопками
          Container(
            height: 60,
            padding: EdgeInsets.symmetric(horizontal: 16.0),
            child: Row(
              children: [
                // Иконка трека
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Theme.of(context).primaryColor.withOpacity(0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.music_note,
                    color: Theme.of(context).primaryColor,
                    size: 24,
                  ),
                ),
                SizedBox(width: 12),

                // Информация о треке
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        trackTitle,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).textTheme.bodyLarge?.color,
                          overflow: TextOverflow.ellipsis,
                        ),
                        maxLines: 1,
                      ),
                      if (_trackBusy || trackType.isNotEmpty)
                        Text(
                          _trackBusy
                              ? 'Открываем запись…'
                              : _getTrackTypeLabel(trackType),
                          style: TextStyle(
                            fontSize: 11,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                        ),
                    ],
                  ),
                ),

                // Кнопка воспроизведения/паузы
                if (_trackBusy)
                  const Padding(
                    padding: EdgeInsets.all(10),
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: _playPause,
                      borderRadius: BorderRadius.circular(20),
                      child: Padding(
                        padding: EdgeInsets.all(8.0),
                        child: Icon(
                          _isPlaying ? Icons.pause : Icons.play_arrow,
                          color: Theme.of(context).primaryColor,
                          size: 30,
                        ),
                      ),
                    ),
                  ),

                SizedBox(width: 12),

                // Время (текущее / общее)
                Text(
                  '${_formatDuration(_position)} / ${_formatDuration(_duration)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),

                SizedBox(width: 10),

                // Кнопка сворачивания плеера
                Material(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    onTap: () {
                      setState(() => _showMiniPlayer = false);
                    },
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: EdgeInsets.all(6.0),
                      child: Icon(
                        Icons.expand_more,
                        size: 18,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Ползунок промотки
          if (!_trackBusy)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
              child: Slider(
                value:
                    _duration.inMilliseconds > 0
                        ? _position.inMilliseconds
                            .clamp(0, _duration.inMilliseconds)
                            .toDouble()
                        : 0,
                min: 0,
                max: _duration.inMilliseconds.toDouble(),
                onChanged: (value) {
                  _seekTo(Duration(milliseconds: value.toInt()));
                },
                activeColor: Theme.of(context).primaryColor,
                inactiveColor: Colors.grey[300],
              ),
            ),
        ],
      ),
    );
  }

  /// Форматирует длительность в строку ММ:СС
  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));
    return '$minutes:$seconds';
  }

  /// Возвращает человекочитаемое название типа трека
  String _getTrackTypeLabel(String type) {
    switch (type) {
      case 'minus':
        return 'минус';
      case 'plus':
        return 'плюс';
      case 'voice':
        return 'голос';
      default:
        return type;
    }
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _audioPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.title,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
        ),
        // Добавляем кнопку музыки в AppBar для надёжности
        actions: [
          if (widget.audioTracks.isNotEmpty)
            IconButton(
              icon: Icon(Icons.music_note, size: 28),
              onPressed: _openMusicSelector,
              tooltip: 'Выбрать музыку',
            ),
        ],
      ),
      body: Stack(
        children: [
          // Основной контент (столбец с PDF и плеером)
          Column(
            children: [
              // PDF View с подсказкой свайпа
              Expanded(
                child: Stack(
                  children: [
                    if (_pdfFailed)
                      const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'Не удалось открыть PDF. Попробуйте скачать ноты заново.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    else
                      PDFView(
                        filePath: widget.pdfPath,
                        enableSwipe: true,
                        swipeHorizontal: false,
                        autoSpacing: false,
                        pageFling: false,
                        pageSnap: false,
                        fitPolicy: FitPolicy.BOTH,
                        onError: (error) {
                          debugPrint('PDF load failed: $error');
                          if (mounted) setState(() => _pdfFailed = true);
                        },
                        onPageError: (page, error) {
                          debugPrint('PDF page $page failed: $error');
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Не удалось показать одну из страниц PDF.',
                                ),
                              ),
                            );
                          }
                        },
                      ),
                  ],
                ),
              ),

              // Мини-плеер (появляется только при выборе трека)
              if (_showMiniPlayer) _buildMiniPlayer(),
            ],
          ),

          // ✅ ГАРАНТИРОВАННЫЙ свайп с правого края
          if (widget.audioTracks.isNotEmpty)
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: 32, // 24–40px оптимально
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (event) {
                  _edgeSwipeStartX = event.position.dx;
                },
                onPointerUp: (event) {
                  final deltaX = _edgeSwipeStartX - event.position.dx;

                  // свайп справа → влево
                  if (deltaX > 40) {
                    _openMusicSelector();
                  }
                },
                child: Container(
                  color: Colors.transparent, // ОБЯЗАТЕЛЬНО
                ),
              ),
            ),
        ],
      ),
      // Кнопка для разворачивания свёрнутого плеера
      floatingActionButton:
          _selectedTrack != null && !_showMiniPlayer
              ? FloatingActionButton(
                onPressed: () => setState(() => _showMiniPlayer = true),
                child: Icon(Icons.music_note),
                backgroundColor: Theme.of(context).primaryColor,
                mini: true,
              )
              : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
    );
  }
}
