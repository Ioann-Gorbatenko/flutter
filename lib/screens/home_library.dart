import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/catalog_pins.dart';
import '../services/library_collections.dart';
import '../services/music_library_repository.dart';
import 'library_collection_dialogs.dart';
import 'library_folders_screen.dart';
import 'music_details_screen.dart';
import 'open_library_score.dart';

class HomeLibrary extends StatefulWidget {
  const HomeLibrary({super.key});

  @override
  State<HomeLibrary> createState() => _HomeLibraryState();
}

class _HomeLibraryState extends State<HomeLibrary> {
  @override
  void initState() {
    super.initState();
    final library = context.read<MusicLibraryRepository?>();
    final collections = context.read<LibraryCollections?>();
    _load(library, collections);
  }

  Future<void> _load(
    MusicLibraryRepository? library,
    LibraryCollections? collections,
  ) async {
    try {
      await Future.wait([
        if (library != null) ...[library.load(), CatalogPins.load()],
        if (collections != null) collections.ready,
      ]);
    } catch (error) {
      debugPrint('Could not read the home library: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<MusicLibraryRepository?>();
    final folders =
        context.watch<LibraryCollections?>()?.folders.toList() ?? [];
    return ValueListenableBuilder<Set<String>>(
      valueListenable: CatalogPins.keys,
      builder: (context, keys, _) {
        final pinned = <Map<String, dynamic>>[
          for (final item in library?.items ?? const <Map<String, dynamic>>[])
            if (keys.contains(CatalogPins.keyFor(item)) &&
                (_hasScore(item) ||
                    MusicLibraryRepository.tracksFor(item).isNotEmpty))
              item,
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (pinned.isNotEmpty)
              _shortcuts(
                title: 'Закреплённые произведения',
                all: 'Все закреплённые',
                rows: pinned.map(_pinnedTile).toList(),
              ),
            if (folders.isNotEmpty)
              _shortcuts(
                title: 'Мои папки',
                all: 'Все папки',
                rows: folders.map(_folderTile).toList(),
              ),
          ],
        );
      },
    );
  }

  Widget _shortcuts({
    required String title,
    required String all,
    required List<Widget Function(BuildContext, {bool inSheet})> rows,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Card(
            margin: EdgeInsets.zero,
            elevation: 0,
            clipBehavior: Clip.antiAlias,
            color: theme.colorScheme.surfaceContainerLow,
            child: Column(
              children: [
                for (final row in rows.take(3)) row(context, inSheet: false),
                if (rows.length > 3)
                  TextButton(
                    onPressed:
                        () => showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          useSafeArea: true,
                          showDragHandle: true,
                          builder:
                              (context) => SafeArea(
                                child: FractionallySizedBox(
                                  heightFactor: 0.72,
                                  child: Column(
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                        ),
                                        child: Text(
                                          title,
                                          style:
                                              Theme.of(
                                                context,
                                              ).textTheme.titleLarge,
                                        ),
                                      ),
                                      Expanded(
                                        child: ListView.builder(
                                          itemCount: rows.length,
                                          itemBuilder:
                                              (context, index) => rows[index](
                                                context,
                                                inSheet: true,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                        ),
                    child: Text(all),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget Function(BuildContext, {bool inSheet}) _pinnedTile(
    Map<String, dynamic> item,
  ) {
    final notes = _hasScore(item);
    final audio = MusicLibraryRepository.tracksFor(item).isNotEmpty;
    return (rowContext, {inSheet = false}) {
      void openNotes() {
        if (inSheet) Navigator.of(rowContext).pop();
        openLibraryScore(context, item);
      }

      void openAudio() =>
          _openPage(rowContext, inSheet, MusicDetailsScreen(item: item));

      return ListTile(
        leading: Icon(
          notes ? Icons.menu_book_outlined : Icons.headphones_outlined,
        ),
        title: Text(
          item['title']?.toString() ?? 'Произведение',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: notes ? openNotes : openAudio,
        trailing:
            notes && audio
                ? IconButton(
                  tooltip: 'Открыть записи',
                  icon: const Icon(Icons.headphones_outlined),
                  onPressed: openAudio,
                )
                : const Icon(Icons.chevron_right),
      );
    };
  }

  Widget Function(BuildContext, {bool inSheet}) _folderTile(
    MusicFolder folder,
  ) =>
      (rowContext, {inSheet = false}) => ListTile(
        leading: Icon(libraryFolderIcons[folder.icon] ?? Icons.folder_outlined),
        title: Text(folder.name, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: const Icon(Icons.chevron_right),
        onTap:
            () => _openPage(
              rowContext,
              inSheet,
              LibraryFolderDetails(id: folder.id),
            ),
      );

  void _openPage(BuildContext rowContext, bool inSheet, Widget page) {
    if (inSheet) Navigator.of(rowContext).pop();
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));
  }

  bool _hasScore(Map<String, dynamic> item) =>
      item['pdfUrl'] is String && (item['pdfUrl'] as String).trim().isNotEmpty;
}
