import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/catalog_availability.dart';
import '../services/music_library_repository.dart';
import '../services/music_playback.dart';
import 'catalog_indicators.dart';
import 'music_player_controls.dart';

class MusicDetailsScreen extends StatefulWidget {
  const MusicDetailsScreen({super.key, required this.item});

  final Map<String, dynamic> item;

  @override
  State<MusicDetailsScreen> createState() => _MusicDetailsScreenState();
}

class _MusicDetailsScreenState extends State<MusicDetailsScreen> {
  CatalogAvailability _offline = const CatalogAvailability();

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
  Widget build(BuildContext context) {
    final player = context.watch<MusicPlayback>();
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final track in MusicLibraryRepository.tracksFor(widget.item)) {
      final type = track['type']?.toString() ?? 'other';
      grouped.putIfAbsent(type, () => []).add(track);
    }

    return Scaffold(
      appBar: AppBar(title: Text(widget.item['title']?.toString() ?? 'Музыка')),
      bottomNavigationBar: const SafeArea(top: false, child: MusicMiniPlayer()),
      body:
          grouped.isEmpty
              ? const Center(
                child: Text('Для этого произведения пока нет записей'),
              )
              : ListView(
                children: [
                  for (final entry in grouped.entries)
                    ExpansionTile(
                      key: PageStorageKey(entry.key),
                      title: Text(switch (entry.key) {
                        'minus' => 'Минусы',
                        'plus' => 'Плюсы',
                        'voice' => 'Голоса',
                        _ => 'Другие записи',
                      }),
                      initiallyExpanded: true,
                      children: [
                        for (final track in entry.value)
                          _trackTile(context, player, track),
                      ],
                    ),
                ],
              ),
    );
  }

  Widget _trackTile(
    BuildContext context,
    MusicPlayback player,
    Map<String, dynamic> track,
  ) {
    final url = track['url'] as String;
    final active = player.isSelected(widget.item, url);
    final pause = active && player.canPause;
    final retry = active && player.phase == MusicPhase.error;
    return ListTile(
      title: Text(track['title']?.toString() ?? 'Без названия'),
      selected: active,
      leading: Icon(
        pause
            ? Icons.pause
            : retry
            ? Icons.refresh
            : Icons.play_arrow,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_offline.hasTrack(widget.item, track) ||
              (active && player.hasLoadedTrack))
            const OfflineMark('Запись доступна офлайн'),
          PopupMenuButton<void>(
            tooltip: 'Действия с записью',
            itemBuilder:
                (_) => [
                  PopupMenuItem(
                    child: const Text('Добавить в очередь'),
                    onTap: () {
                      final added = player.enqueue(widget.item, track);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            added
                                ? 'Запись добавлена в очередь'
                                : 'Запись уже в очереди',
                          ),
                        ),
                      );
                    },
                  ),
                ],
          ),
        ],
      ),
      onTap: () async {
        await player.select(widget.item, url);
        if (mounted) await _loadOfflineStatus();
      },
    );
  }
}
