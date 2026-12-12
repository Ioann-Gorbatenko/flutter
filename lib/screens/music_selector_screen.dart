// lib/screens/music_selector_screen.dart
import 'package:flutter/material.dart';
import '../services/catalog_availability.dart';
import 'catalog_indicators.dart';

/// Экран выбора аудиотрека для нот
/// Открывается свайпом влево на странице нот
/// Возвращает выбранный трек через Navigator.pop()
class MusicSelectorScreen extends StatelessWidget {
  final List<Map<String, dynamic>> tracks;
  final String noteTitle;
  final Object? noteId;
  final CatalogAvailability offline;

  const MusicSelectorScreen({
    required this.tracks,
    required this.noteTitle,
    this.noteId,
    this.offline = const CatalogAvailability(),
  });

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
    // Группируем треки по типу
    final Map<String, List<Map<String, dynamic>>> grouped = {};
    for (final track in tracks) {
      final type = track['type'] ?? 'other';
      grouped.putIfAbsent(type, () => []);
      grouped[type]!.add(Map<String, dynamic>.from(track));
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Музыка: $noteTitle'),
        leading: IconButton(
          icon: Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context, null),
          tooltip: 'Отмена',
        ),
      ),
      body:
          tracks.isEmpty
              ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.music_off,
                        size: 64,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      SizedBox(height: 16),
                      Text(
                        'Аудио отсутствует',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Для этой композиции нет аудиозаписей',
                        style: TextStyle(fontSize: 14, color: Colors.grey[500]),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              )
              : Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 8.0),
                    child: Text(
                      'Выберите трек для сопровождения',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      padding: EdgeInsets.symmetric(
                        horizontal: 16.0,
                        vertical: 8.0,
                      ),
                      itemCount: grouped.entries.length,
                      itemBuilder: (context, index) {
                        final entry = grouped.entries.elementAt(index);
                        return Card(
                          margin: EdgeInsets.only(bottom: 12.0),
                          elevation: 2,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(12.0),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.surface,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(12),
                                  ),
                                ),
                                child: Text(
                                  _typeTitle(entry.key),
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color:
                                        Theme.of(context).colorScheme.primary,
                                  ),
                                ),
                              ),
                              ...entry.value.asMap().entries.map((entryMap) {
                                final track = entryMap.value;
                                final indexInGroup = entryMap.key;
                                final title =
                                    track['title'] as String? ?? 'Без названия';
                                final type = track['type'] as String? ?? '';

                                return InkWell(
                                  onTap: () {
                                    // Возвращаем выбранный трек обратно
                                    Navigator.pop(context, track);
                                  },
                                  child: Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 16.0,
                                      vertical: 12.0,
                                    ),
                                    decoration: BoxDecoration(
                                      border: Border(
                                        bottom: BorderSide(
                                          color:
                                              indexInGroup ==
                                                      entry.value.length - 1
                                                  ? Colors.transparent
                                                  : Theme.of(context)
                                                      .colorScheme
                                                      .surfaceContainerHighest,
                                          width: 1,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 40,
                                          height: 40,
                                          decoration: BoxDecoration(
                                            color: Theme.of(
                                              context,
                                            ).primaryColor.withOpacity(0.1),
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(
                                            Icons.music_note,
                                            color:
                                                Theme.of(context).primaryColor,
                                            size: 20,
                                          ),
                                        ),
                                        SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                title,
                                                style: TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              if (type.isNotEmpty)
                                                Text(
                                                  _typeTitle(type),
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color:
                                                        Theme.of(context)
                                                            .colorScheme
                                                            .onSurfaceVariant,
                                                  ),
                                                  maxLines: 1,
                                                ),
                                            ],
                                          ),
                                        ),
                                        if (offline.hasTrack({
                                          'id': noteId,
                                          'title': noteTitle,
                                        }, track)) ...[
                                          const OfflineMark(
                                            'Запись доступна офлайн',
                                          ),
                                          const SizedBox(width: 8),
                                        ],
                                        Icon(
                                          Icons.arrow_forward_ios,
                                          size: 16,
                                          color:
                                              Theme.of(
                                                context,
                                              ).colorScheme.onSurfaceVariant,
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }).toList(),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  // УБРАНА подсказка возврата
                ],
              ),
    );
  }
}
