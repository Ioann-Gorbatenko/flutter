import 'package:flutter/material.dart';

import '../services/catalog_pins.dart';
import 'catalog_indicators.dart';
import 'help_screen.dart';
import 'library_catalog_state.dart';
import 'library_item_actions.dart';
import 'music_details_screen.dart';

class MusicScreen extends StatefulWidget {
  const MusicScreen({super.key});

  @override
  State<MusicScreen> createState() => _MusicScreenState();
}

class _MusicScreenState extends State<MusicScreen>
    with LibraryCatalogState<MusicScreen> {
  @override
  bool get notes => false;

  @override
  Widget build(BuildContext context) {
    final ordered = orderedItems;
    final pinned = ordered.isNotEmpty && CatalogPins.isPinned(ordered.first);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Музыка'),
        actions: [...libraryActions, const HelpButton(HelpTopic.music)],
      ),
      body: Column(
        children: [
          if (library.refreshing) const LinearProgressIndicator(),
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
                              : 'Обновите каталог, чтобы загрузить список записей.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                    : ListView.builder(
                      itemCount: ordered.length + (pinned ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (pinned && index == 0)
                          return const CatalogPinnedHeader();
                        final item = ordered[index - (pinned ? 1 : 0)];
                        return ListTile(
                          title: libraryTitle(item),
                          subtitle: libraryTags(item),
                          leading:
                              CatalogPins.isPinned(item)
                                  ? const CatalogPinMark()
                                  : null,
                          titleAlignment: ListTileTitleAlignment.top,
                          trailing: LibraryItemActions(
                            item: item,
                            notes: notes,
                            offline: offline,
                            collections: collections,
                            downloads: downloads,
                            onChanged: refreshOffline,
                          ),
                          onLongPress: () => toggleCatalogPin(context, item),
                          onTap: () async {
                            await Navigator.of(context).push<void>(
                              MaterialPageRoute(
                                builder: (_) => MusicDetailsScreen(item: item),
                              ),
                            );
                            if (mounted) await refreshOffline();
                          },
                        );
                      },
                    ),
          ),
        ],
      ),
      floatingActionButton: downloadButton,
    );
  }
}
