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
  StreamSubscription<Duration>? _positionSubscription;

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _playTrack(String url, String title, String fileName) async {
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

    // Новый трек
    if (_isPlaying) {
      await _player.pause();
    }
    _positionSubscription?.cancel();

    try {
      final file = await AudioCacheService.getAudioFile(url, fileName);
      await _player.setFilePath(file.path);
      final newDuration = _player.duration ?? Duration.zero;

      if (!mounted) return;

      // Обновляем UI СРАЗУ
      setState(() {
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
            content: Text('Ошибка: ${e.toString().substring(0, 80)}...'),
          ),
        );
        setState(() {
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
                  final itemId = widget.item['id'] as String? ?? 'unknown_item';
                  final audioId = audioItem['id'] as String? ?? 'unknown_audio';
                  final fileName = '${itemId}_$audioId.mp3';

                  final isCurrent = _currentTrackUrl == url;
                  final isExpanded = _expandedTrackUrl == url;

                  return Column(
                    children: [
                      ListTile(
                        title: Text(title),
                        leading: IconButton(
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
                              url.isEmpty
                                  ? null
                                  : () => _playTrack(url, title, fileName),
                        ),
                        trailing:
                            isExpanded
                                ? Text(
                                  '${_position.inMinutes}:${(_position.inSeconds % 60).toString().padLeft(2, '0')}'
                                  ' / '
                                  '${_duration.inMinutes}:${(_duration.inSeconds % 60).toString().padLeft(2, '0')}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey,
                                  ),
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
