import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/audio_cache_service.dart';
import '../services/catalog_availability.dart';
import '../services/catalog_pins.dart';
import '../services/library_collections.dart';
import '../services/library_downloads.dart';
import '../services/music_library_repository.dart';
import '../services/pdf_cache_service.dart';
import 'catalog_indicators.dart';
import 'library_collection_dialogs.dart';
import 'library_download_dialog.dart';
import 'library_tags_screen.dart';
import 'music_details_screen.dart';
import 'open_library_score.dart';

class LibraryItemActions extends StatelessWidget {
  const LibraryItemActions({
    super.key,
    required this.item,
    required this.notes,
    required this.offline,
    required this.collections,
    required this.downloads,
    required this.onChanged,
  });

  final Map<String, dynamic> item;
  final bool notes;
  final CatalogAvailability offline;
  final LibraryCollections collections;
  final LibraryDownloads downloads;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final hasNotes = CatalogAvailability.pdfFileName(item) != null;
    final hasMusic = MusicLibraryRepository.tracksFor(item).isNotEmpty;
    final plan = LibraryDownloadPlan.all([item], offline);
    final status =
        notes
            ? (offline.hasNotes(item) ? 'Ноты доступны офлайн' : null)
            : offline.musicStatus(item);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (status != null) OfflineMark(status),
        PopupMenuButton<String>(
          tooltip: 'Действия с произведением',
          onSelected: (action) => _act(context, action),
          itemBuilder:
              (_) => [
                PopupMenuItem(
                  value: 'pin',
                  child: Text(
                    CatalogPins.isPinned(item) ? 'Открепить' : 'Закрепить',
                  ),
                ),
                if (hasNotes)
                  const PopupMenuItem(
                    value: 'notes',
                    child: Text('Открыть ноты'),
                  ),
                if (hasMusic)
                  const PopupMenuItem(
                    value: 'music',
                    child: Text('Открыть музыку'),
                  ),
                if (plan.missing.isNotEmpty)
                  const PopupMenuItem(
                    value: 'download',
                    child: Text('Скачать материалы'),
                  ),
                if (plan.available > 0 && !downloads.running)
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('Удалить локальную копию'),
                  ),
                const PopupMenuItem(
                  value: 'folder',
                  child: Text('Добавить в папку'),
                ),
                const PopupMenuItem(
                  value: 'tag',
                  child: Text('Теги произведения'),
                ),
              ],
        ),
      ],
    );
  }

  Future<void> _act(BuildContext context, String action) async {
    switch (action) {
      case 'pin':
        await toggleCatalogPin(context, item);
      case 'notes':
        await openLibraryScore(context, item);
      case 'music':
        await Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => MusicDetailsScreen(item: item)),
        );
      case 'download':
        await showDialog<void>(
          context: context,
          builder:
              (_) => LibraryDownloadDialog(
                downloads: downloads,
                works: [item],
                notes: true,
                includeAudio: true,
                scope: CatalogPins.keyFor(item),
              ),
        );
      case 'delete':
        await _delete(context);
      case 'folder':
        await _chooseFolder(context);
      case 'tag':
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder:
                (_) => LibraryTagsScreen(
                  collections: collections,
                  workKey: CatalogPins.keyFor(item),
                ),
          ),
        );
    }
    if (context.mounted &&
        {'notes', 'music', 'download', 'delete'}.contains(action)) {
      await onChanged();
    }
  }

  Future<void> _chooseFolder(BuildContext context) async {
    final key = CatalogPins.keyFor(item);
    final id = await showDialog<String>(
      context: context,
      builder:
          (context) => ListenableBuilder(
            listenable: collections,
            builder:
                (context, _) => AlertDialog(
                  scrollable: true,
                  title: const Text('Добавить в папку'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final folder in collections.folders)
                        ListTile(
                          leading: Icon(
                            libraryFolderIcons[folder.icon] ??
                                Icons.folder_outlined,
                            color: Color(folder.color),
                          ),
                          title: Text(folder.name),
                          subtitle:
                              folder.works.contains(key)
                                  ? const Text('Уже добавлено')
                                  : null,
                          enabled: !folder.works.contains(key),
                          onTap: () => Navigator.pop(context, folder.id),
                        ),
                      TextButton.icon(
                        onPressed:
                            () => editLibraryFolder(context, collections),
                        icon: const Icon(Icons.create_new_folder_outlined),
                        label: const Text('Новая папка'),
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Закрыть'),
                    ),
                  ],
                ),
          ),
    );
    if (id != null && context.mounted) {
      await saveLibraryChange(context, () => collections.addWorks(id, [item]));
    }
  }

  Future<void> _delete(BuildContext context) async {
    final confirmed = await confirmLibraryAction(
      context,
      'Удалить локальные копии?',
      'Скачанные ноты и записи произведения будут удалены с устройства, в том числе из других подборок.',
    );
    if (!confirmed || !context.mounted || downloads.running) return;
    try {
      final directory = await getApplicationDocumentsDirectory();
      final pdf = CatalogAvailability.pdfFileName(item);
      final audio = <String>{};
      for (final track in MusicLibraryRepository.tracksFor(item)) {
        audio.add(AudioCacheService.fileName(track['url'] as String));
        audio.addAll(
          AudioCacheService.legacyNames(item['id'], item['title'], track['id']),
        );
      }
      for (final path in [
        if (pdf != null) '${directory.path}/pdf/$pdf',
        for (final name in audio) '${directory.path}/audio/$name',
      ]) {
        final file = File(path);
        if (await file.exists()) await file.delete();
      }
      if (pdf != null) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(PdfCacheService.titleKey(pdf));
      }
    } catch (error) {
      debugPrint('Could not delete library material: $error');
      if (context.mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Не удалось удалить все локальные копии.'),
          ),
        );
    }
  }
}
