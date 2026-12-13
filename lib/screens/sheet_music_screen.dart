import 'package:flutter/material.dart';

import '../services/catalog_pins.dart';
import 'catalog_indicators.dart';
import 'choir_basics_screen.dart';
import 'help_screen.dart';
import 'library_catalog_state.dart';
import 'library_item_actions.dart';
import 'library_folders_screen.dart';
import 'open_library_score.dart';

class SheetMusicScreen extends StatefulWidget {
  const SheetMusicScreen({super.key});

  @override
  State<SheetMusicScreen> createState() => _SheetMusicScreenState();
}

class _SheetMusicScreenState extends State<SheetMusicScreen>
    with LibraryCatalogState<SheetMusicScreen> {
  bool _showFolders = false;

  @override
  bool get notes => true;

  @override
  Widget build(BuildContext context) {
    final ordered = orderedItems;
    final pinned = ordered.isNotEmpty && CatalogPins.isPinned(ordered.first);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ноты'),
        actions: [
          ...libraryActions,
          IconButton(
            tooltip: 'Хор с нуля',
            icon: const Icon(Icons.school_outlined),
            onPressed: () => ChoirBasicsScreen.open(context),
          ),
          const HelpButton(HelpTopic.notes),
        ],
      ),
      body: Column(
        children: [
          if (library.refreshing) const LinearProgressIndicator(),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Все произведения')),
                ButtonSegment(value: true, label: Text('Мои папки')),
              ],
              selected: {_showFolders},
              onSelectionChanged:
                  (value) => setState(() => _showFolders = value.single),
            ),
          ),
          if (_showFolders)
            Expanded(child: LibraryFoldersScreen(offline: offline))
          else ...[
            librarySearch,
            tagFilterButton,
            Expanded(
              child:
                  ordered.isEmpty
                      ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            searchController.text.trim().isNotEmpty ||
                                    hasTagFilters
                                ? 'По вашему запросу ничего не найдено.'
                                : 'Обновите каталог, чтобы загрузить список нот.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                      : ListView.builder(
                        itemCount: ordered.length + (pinned ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (pinned && index == 0)
                            return const CatalogPinnedHeader();
                          final note = ordered[index - (pinned ? 1 : 0)];
                          return ListTile(
                            title: libraryTitle(note),
                            subtitle: libraryTags(note),
                            leading:
                                CatalogPins.isPinned(note)
                                    ? const CatalogPinMark()
                                    : null,
                            titleAlignment: ListTileTitleAlignment.top,
                            trailing: LibraryItemActions(
                              item: note,
                              notes: notes,
                              offline: offline,
                              collections: collections,
                              downloads: downloads,
                              onChanged: refreshOffline,
                            ),
                            onLongPress: () => toggleCatalogPin(context, note),
                            onTap: () async {
                              await openLibraryScore(context, note);
                              if (mounted) await refreshOffline();
                            },
                          );
                        },
                      ),
            ),
          ],
        ],
      ),
      floatingActionButton: _showFolders ? null : downloadButton,
    );
  }
}
