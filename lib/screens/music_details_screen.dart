import '../services/user_error_message.dart';
import '../services/catalog_availability.dart';
import 'catalog_indicators.dart';
// lib/screens/music_details_screen.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_application_1/services/audio_cache_service.dart';
import 'package:just_audio/just_audio.dart';

class MusicDetailsScreen extends StatefulWidget {
  final Map<String, dynamic> item;

  const MusicDetailsScreen({required this.item});

  @override
  State<MusicDetailsScreen> createState() => _MusicDetailsScreenState();
}

class _MusicDetailsScreenState extends State<MusicDetailsScreen> {
  final AudioPlayer _player = AudioPlayer();
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  String? _currentTrackUrl;
  String? _expandedTrackUrl;
  bool _isPlaying = false;
  String? _loadingUrl;
  StreamSubscription<Duration>? _positionSubscription;
  CatalogAvailability _offline = const CatalogAvailability();
  final _fetchedUrls = <String>{};

  @override
  void initState() {
    super.initState();
    _loadOfflineStatus();
  }

  Future<void> _loadOfflineStatus() async {
    try {
      final status = await CatalogAvailability.read();
      if (mounted) setState(() => _offline = status);
    } catch (error) {
      debugPrint('Could not scan offline files: $error');
    }
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _playTrack(String url, List<String> legacy) async {
    if (_loadingUrl != null) return;
    if (_currentTrackUrl == url) {
      // Toggle play/pause — СНАЧАЛА обновляем UI
      if (_isPlaying) {
        setState(() => _isPlaying = false);
        await _player.pause();
      } else {
        setState(() => _isPlaying = true);
        await _player.play();
      }
      return;
    }

    setState(() => _loadingUrl = url);
    try {
      if (_isPlaying) await _player.pause();
      _positionSubscription?.cancel();
      final file = await AudioCacheService.getAudioFile(url, legacy: legacy);
      if (!mounted) return;
      setState(() => _fetchedUrls.add(url));
      await _player.setFilePath(file.path);
      final newDuration = _player.duration ?? Duration.zero;

      if (!mounted) return;

      // Обновляем UI СРАЗУ
      setState(() {
        _loadingUrl = null;
        _currentTrackUrl = url;
        _expandedTrackUrl = url;
        _isPlaying = true;
        _duration = newDuration;
        _position = Duration.zero;
      });

      _positionSubscription = _player.positionStream.listen((position) {
        if (mounted) setState(() => _position = position);
      });

      await _player.play();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              userErrorMessage(e, 'Не удалось воспроизвести запись'),
            ),
          ),
        );
        setState(() {
          if (_loadingUrl == url) _loadingUrl = null;
          _isPlaying = false;
          _expandedTrackUrl = null;
          _currentTrackUrl = null;
        });
      }
    }
  }

  void _onSeek(double value) {
    _player.seek(Duration(milliseconds: value.toInt()));
  }

  String _typeTitle(String type) {
    switch (type) {
      case 'minus':
        return '🎧 Минусы';
      case 'plus':
        return '🎧 Плюсы';
      case 'voice':
        return '🎤 Голоса';
      default:
        return '🎵 Другое';
    }
  }

  @override
  Widget build(BuildContext context) {
    final List audio = widget.item['audio'] ?? [];

    if (audio.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.item['title'])),
        body: Center(
          child: Text(
            'Аудио для этой композиции отсутствует',
            style: TextStyle(color: Colors.grey),
          ),
        ),
      );
    }

    final Map<String, List<Map<String, dynamic>>> grouped = {};
    for (final a in audio) {
      final type = a['type'] ?? 'other';
      grouped.putIfAbsent(type, () => []);
      grouped[type]!.add(Map<String, dynamic>.from(a));
    }

    return Scaffold(
      appBar: AppBar(title: Text(widget.item['title'])),
      body: ListView.builder(
        itemCount: grouped.entries.length,
        itemBuilder: (context, index) {
          final entry = grouped.entries.elementAt(index);
          return ExpansionTile(
            title: Text(_typeTitle(entry.key)),
            initiallyExpanded: true,
            children:
                entry.value.map((audioItem) {
                  final title = audioItem['title'] as String? ?? 'Без названия';
                  final url = (audioItem['url'] as String?)?.trim() ?? '';
                  final legacy = AudioCacheService.legacyNames(
                    widget.item['id'],
                    widget.item['title'],
                    audioItem['id'],
                  );
                  final isCurrent = _currentTrackUrl == url;
                  final isExpanded = _expandedTrackUrl == url;
                  final isOffline =
                      _fetchedUrls.contains(url) ||
                      _offline.hasTrack(widget.item, audioItem);

                  return Column(
                    children: [
                      ListTile(
                        title: Text(title),
                        leading:
                            _loadingUrl == url
                                ? const SizedBox.square(
                                  dimension: 48,
                                  child: Center(
                                    child: SizedBox.square(
                                      dimension: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        semanticsLabel: 'Открываем запись',
                                      ),
                                    ),
                                  ),
                                )
                                : IconButton(
                                  icon: Icon(
                                    isCurrent && _isPlaying
                                        ? Icons.pause
                                        : Icons.play_arrow,
                                    color:
                                        isCurrent
                                            ? Theme.of(context).primaryColor
                                            : null,
                                  ),
                                  onPressed:
                                      url.isEmpty || _loadingUrl != null
                                          ? null
                                          : () => _playTrack(url, legacy),
                                ),
                        trailing:
                            isExpanded || isOffline
                                ? Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (isOffline)
                                      const OfflineMark(
                                        'Запись доступна офлайн',
                                      ),
                                    if (isExpanded && isOffline)
                                      const SizedBox(width: 8),
                                    if (isExpanded)
                                      Text(
                                        '${_position.inMinutes}:${(_position.inSeconds % 60).toString().padLeft(2, '0')}'
                                        ' / '
                                        '${_duration.inMinutes}:${(_duration.inSeconds % 60).toString().padLeft(2, '0')}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color:
                                              Theme.of(
                                                context,
                                              ).colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                  ],
                                )
                                : null,
                      ),
                      if (isExpanded)
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 4,
                          ),
                          child: Slider(
                            value:
                                _duration.inMilliseconds > 0
                                    ? _position.inMilliseconds
                                        .clamp(0, _duration.inMilliseconds)
                                        .toDouble()
                                    : 0,
                            min: 0,
                            max: _duration.inMilliseconds.toDouble(),
                            onChanged: _onSeek,
                          ),
                        ),
                    ],
                  );
                }).toList(),
          );
        },
      ),
    );
  }
}
