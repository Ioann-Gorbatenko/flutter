import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/music_playback.dart';
import 'open_library_score.dart';

class MusicMiniPlayer extends StatelessWidget {
  const MusicMiniPlayer({super.key, this.showNotes = true});

  final bool showNotes;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<MusicPlayback?>();
    if (player == null || player.current == null) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final score = player.work!;
    final subtitle = switch (player.phase) {
      MusicPhase.opening => 'Открываем запись…',
      MusicPhase.buffering => 'Загружаем звук…',
      MusicPhase.error => player.errorMessage!,
      _ => player.trackTitle,
    };
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: ListTile(
                  dense: true,
                  contentPadding: const EdgeInsetsDirectional.only(
                    start: 12,
                    end: 4,
                  ),
                  leading: const _Artwork(size: 36),
                  title: Text(
                    player.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => _expand(context, player),
                ),
              ),
              if (showNotes && _hasScore(score))
                IconButton(
                  tooltip: 'Открыть ноты текущей записи',
                  onPressed: () => openLibraryScore(context, score),
                  icon: const Icon(Icons.description_outlined),
                ),
              _PlayPause(player: player),
              IconButton(
                tooltip: 'Закрыть плеер',
                onPressed: player.stop,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          _Position(player: player, compact: true),
        ],
      ),
    );
  }

  Future<void> _expand(BuildContext context, MusicPlayback player) async {
    final score = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _FullPlayer(player: player, showNotes: showNotes),
    );
    if (context.mounted && score != null) {
      await openLibraryScore(context, score);
    }
  }
}

bool _hasScore(Map<String, dynamic>? work) =>
    (work?['pdfUrl'] as String?)?.trim().isNotEmpty == true;

class _FullPlayer extends StatelessWidget {
  const _FullPlayer({required this.player, required this.showNotes});

  final MusicPlayback player;
  final bool showNotes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: player,
      builder:
          (context, _) =>
              player.current == null
                  ? const SafeArea(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Плеер закрыт'),
                    ),
                  )
                  : SafeArea(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const _Artwork(size: 104),
                          const SizedBox(height: 16),
                          Text(
                            player.title,
                            style: theme.textTheme.headlineSmall,
                            textAlign: TextAlign.center,
                          ),
                          Text(
                            player.trackTitle,
                            style: theme.textTheme.bodyLarge,
                            textAlign: TextAlign.center,
                          ),
                          if (player.errorMessage case final message?)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Text(
                                message,
                                style: TextStyle(
                                  color: theme.colorScheme.error,
                                ),
                              ),
                            ),
                          const SizedBox(height: 12),
                          _Position(
                            key: ObjectKey(player.current),
                            player: player,
                          ),
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 12,
                            children: [
                              IconButton(
                                tooltip: 'Предыдущая запись',
                                onPressed:
                                    player.canPrevious
                                        ? player.skipToPrevious
                                        : null,
                                icon: const Icon(Icons.skip_previous),
                              ),
                              IconButton(
                                tooltip: 'На 5 секунд назад',
                                onPressed:
                                    player.hasLoadedTrack
                                        ? () => player.skipSeconds(-5)
                                        : null,
                                icon: const Icon(Icons.replay_5),
                              ),
                              _PlayPause(player: player, prominent: true),
                              IconButton(
                                tooltip: 'На 5 секунд вперёд',
                                onPressed:
                                    player.hasLoadedTrack
                                        ? () => player.skipSeconds(5)
                                        : null,
                                icon: const Icon(Icons.forward_5),
                              ),
                              IconButton(
                                tooltip: 'Следующая запись',
                                onPressed:
                                    player.canNext ? player.skipToNext : null,
                                icon: const Icon(Icons.skip_next),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              IconButton(
                                tooltip: 'В начало записи',
                                onPressed:
                                    player.hasLoadedTrack
                                        ? () => player.seek(Duration.zero)
                                        : null,
                                icon: const Icon(Icons.first_page),
                              ),
                              IconButton(
                                tooltip:
                                    player.repeats
                                        ? 'Выключить повтор'
                                        : 'Повторять запись',
                                isSelected: player.repeats,
                                onPressed: player.toggleRepeat,
                                icon: const Icon(Icons.repeat),
                                selectedIcon: Icon(
                                  Icons.repeat_one,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                              PopupMenuButton<double>(
                                tooltip: 'Скорость воспроизведения',
                                initialValue: player.speed,
                                onSelected: player.setSpeed,
                                itemBuilder:
                                    (_) => [
                                      for (final speed in musicSpeeds)
                                        PopupMenuItem(
                                          value: speed,
                                          child: Text('$speed×'),
                                        ),
                                    ],
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Text(
                                    '${player.speed}×',
                                    style: theme.textTheme.labelLarge,
                                  ),
                                ),
                              ),
                              if (showNotes && _hasScore(player.work))
                                OutlinedButton.icon(
                                  onPressed:
                                      () => Navigator.pop(context, player.work),
                                  icon: const Icon(Icons.description_outlined),
                                  label: const Text('Ноты'),
                                ),
                            ],
                          ),
                          if (player.entries.length > 1)
                            ExpansionTile(
                              tilePadding: EdgeInsets.zero,
                              title: const Text('Очередь воспроизведения'),
                              subtitle: Text(
                                '${player.currentIndex + 1} из ${player.entries.length}',
                              ),
                              children: [
                                for (final (index, entry)
                                    in player.entries.indexed)
                                  ListTile(
                                    title: Text(
                                      entry.trackTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Text(
                                      entry.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    selected: index == player.currentIndex,
                                    onTap: () => player.skipToQueueItem(index),
                                  ),
                                TextButton(
                                  onPressed: player.clearQueue,
                                  child: const Text('Очистить очередь'),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
    );
  }
}

class _Artwork extends StatelessWidget {
  const _Artwork({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(10),
    child: Image.asset(
      musicArtwork,
      width: size,
      height: size,
      excludeFromSemantics: true,
    ),
  );
}

class _PlayPause extends StatelessWidget {
  const _PlayPause({required this.player, this.prominent = false});

  final MusicPlayback player;
  final bool prominent;

  @override
  Widget build(BuildContext context) {
    final pause = player.canPause;
    final action =
        player.current == null
            ? null
            : pause
            ? player.pause
            : player.play;
    final tooltip =
        pause
            ? 'Пауза'
            : player.phase == MusicPhase.error
            ? 'Повторить'
            : 'Воспроизвести';
    final icon = Icon(
      pause
          ? Icons.pause
          : player.phase == MusicPhase.error
          ? Icons.refresh
          : Icons.play_arrow,
    );
    return prominent
        ? IconButton.filled(
          onPressed: action,
          tooltip: tooltip,
          icon: icon,
          iconSize: 32,
        )
        : IconButton(onPressed: action, tooltip: tooltip, icon: icon);
  }
}

class _Position extends StatefulWidget {
  const _Position({super.key, required this.player, this.compact = false});

  final MusicPlayback player;
  final bool compact;

  @override
  State<_Position> createState() => _PositionState();
}

class _PositionState extends State<_Position> {
  double? _preview;

  String _time(Duration value) =>
      '${value.inMinutes}:${(value.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) => StreamBuilder<Duration>(
    stream: widget.player.positions,
    builder: (context, _) {
      final player = widget.player;
      final duration = player.duration.inMilliseconds;
      final position = player.position.inMilliseconds.clamp(0, duration);
      final busy =
          player.phase == MusicPhase.opening ||
          player.phase == MusicPhase.buffering;
      if (widget.compact || busy) {
        return LinearProgressIndicator(
          minHeight: widget.compact ? 2 : 4,
          value:
              busy
                  ? null
                  : duration == 0
                  ? 0
                  : position / duration,
          semanticsLabel: busy ? 'Загрузка записи' : 'Ход воспроизведения',
        );
      }
      final displayed = (_preview ?? position).clamp(0, duration);
      return Column(
        children: [
          Slider(
            value: displayed.toDouble(),
            max: duration == 0 ? 1 : duration.toDouble(),
            onChanged:
                duration == 0
                    ? null
                    : (value) => setState(() => _preview = value),
            onChangeEnd: (value) {
              setState(() => _preview = null);
              player.seek(Duration(milliseconds: value.round()));
            },
            semanticFormatterCallback:
                (value) => _time(Duration(milliseconds: value.round())),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(_time(Duration(milliseconds: displayed.round()))),
              Text(_time(player.duration)),
            ],
          ),
        ],
      );
    },
  );
}
