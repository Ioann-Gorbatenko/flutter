import 'package:flutter/material.dart';
import 'package:flutter_application_1/services/audio_cache_service.dart';
import 'package:just_audio/just_audio.dart';

class AudioPlayerWidget extends StatefulWidget {
  final String title;
  final String url;
  final String fileName;

  const AudioPlayerWidget({
    required this.title,
    required this.url,
    required this.fileName,
  });

  @override
  State<AudioPlayerWidget> createState() => _AudioPlayerWidgetState();
}

class _AudioPlayerWidgetState extends State<AudioPlayerWidget> {
  final AudioPlayer _player = AudioPlayer();
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final file = await AudioCacheService.getAudioFile(
      widget.url,
      legacy: [widget.fileName],
    );

    await _player.setFilePath(file.path);

    _duration = _player.duration ?? Duration.zero;

    _player.positionStream.listen((p) {
      setState(() => _position = p);
    });

    setState(() => _loading = false);
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.title, style: TextStyle(fontSize: 18)),
        Row(
          children: [
            IconButton(
              icon: Icon(_player.playing ? Icons.pause : Icons.play_arrow),
              onPressed:
                  _loading
                      ? null
                      : () {
                        _player.playing ? _player.pause() : _player.play();
                      },
            ),
            Text(
              '${_position.inMinutes}:${(_position.inSeconds % 60).toString().padLeft(2, '0')}'
              ' / '
              '${_duration.inMinutes}:${(_duration.inSeconds % 60).toString().padLeft(2, '0')}',
            ),
          ],
        ),
        Slider(
          min: 0,
          max: _duration.inMilliseconds.toDouble(),
          value:
              _position.inMilliseconds
                  .clamp(0, _duration.inMilliseconds)
                  .toDouble(),
          onChanged: (v) {
            _player.seek(Duration(milliseconds: v.toInt()));
          },
        ),
      ],
    );
  }
}
