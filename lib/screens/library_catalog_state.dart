import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/catalog_availability.dart';
import '../services/catalog_pins.dart';
import '../services/library_downloads.dart';
import '../services/library_collections.dart';
import '../services/music_library_repository.dart';
import '../services/user_error_message.dart';
import 'library_download_dialog.dart';
import 'library_tags_screen.dart';

mixin LibraryCatalogState<T extends StatefulWidget> on State<T> {
  bool get notes;
  late final MusicLibraryRepository library;
  late final LibraryDownloads downloads;
  late final LibraryCollections collections;
  TagFilter _tagFilter = (common: {}, personal: {});
  final searchController = TextEditingController();
  LibrarySort sort = LibrarySort.ascending;
  CatalogAvailability offline = const CatalogAvailability();
  String get _sortKey => notes ? 'notes_library_sort' : 'music_library_sort';

  @override
  void initState() {
    super.initState();
    library = context.read<MusicLibraryRepository>()..addListener(_rebuild);
    downloads =
        context.read<LibraryDownloads>()..addListener(_downloadProgress);
    collections =
        context.read<LibraryCollections>()..addListener(_collectionsChanged);
    CatalogPins.keys.addListener(_rebuild);
    _loadSettings();
    refreshOffline();
  }

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final name = prefs.getString(_sortKey);
      if (mounted) {
        setState(
          () =>
              sort = LibrarySort.values.firstWhere(
                (value) => value.name == name,
                orElse: () => LibrarySort.ascending,
              ),
        );
      }
      await Future.wait([
        CatalogPins.load(),
        library.load(),
        collections.ready,
      ]);
    } catch (error) {
      debugPrint('Could not read the catalog settings: $error');
    }
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  void _collectionsChanged() {
    if (!mounted) return;
    setState(() {
      _tagFilter = (
        common: _tagFilter.common,
        personal:
            _tagFilter.personal
                .where((id) => collections.tag(id) != null)
                .toSet(),
      );
    });
  }

  Iterable<String> _commonTags(Map<String, dynamic> item) {
    final tags = item['tags'];
    return tags is List ? tags.whereType<String>() : const [];
  }

  bool get hasTagFilters =>
      _tagFilter.common.isNotEmpty || _tagFilter.personal.isNotEmpty;

  Future<void> _selectTags() async {
    final common =
        library.works(notes: notes).expand(_commonTags).toSet().toList()..sort(
          (a, b) => MusicLibraryRepository.normalize(
            a,
          ).compareTo(MusicLibraryRepository.normalize(b)),
        );
    final selected = await selectLibraryTags(
      context,
      collections,
      common,
      _tagFilter,
    );
    if (mounted && selected != null) setState(() => _tagFilter = selected);
  }

  Widget? libraryTags(Map<String, dynamic> item) {
    final key = CatalogPins.keyFor(item);
    final tags = [
      ..._commonTags(item),
      for (final tag in collections.tags)
        if (tag.works.contains(key)) tag.name,
    ];
    return tags.isEmpty
        ? null
        : Text(tags.join(', '), maxLines: 2, overflow: TextOverflow.ellipsis);
  }

  void _downloadProgress() {
    if (!downloads.running) refreshOffline();
  }

  Future<void> refreshOffline() async {
    try {
      final status = await CatalogAvailability.read();
      if (mounted) setState(() => offline = status);
    } catch (error) {
      debugPrint('Could not scan offline files: $error');
    }
  }

  List<Map<String, dynamic>> get orderedItems {
    final results =
        library
            .works(notes: notes)
            .where(
              (item) =>
                  MusicLibraryRepository.matches(item, searchController.text) &&
                  _tagFilter.common.every(_commonTags(item).contains) &&
                  _tagFilter.personal.every(
                    (id) =>
                        collections
                            .tag(id)
                            ?.works
                            .contains(CatalogPins.keyFor(item)) ==
                        true,
                  ),
            )
            .toList()
          ..sort((first, second) => library.compare(first, second, sort));
    return CatalogPins.pinnedFirst(results);
  }

  Future<void> _sortBy(LibrarySort value) async {
    setState(() => sort = value);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_sortKey, value.name);
    } catch (error) {
      debugPrint('Could not save library sort: $error');
    }
  }

  Future<void> _refreshCatalog() async {
    if (library.refreshing) return;
    try {
      await library.refresh();
      await refreshOffline();
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Каталог обновлён')));
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              userErrorMessage(error, 'Не удалось обновить каталог'),
            ),
          ),
        );
    }
  }

  List<Widget> get libraryActions => [
    IconButton(
      tooltip: 'Обновить каталог',
      onPressed: library.refreshing ? null : _refreshCatalog,
      icon: const Icon(Icons.refresh),
    ),
    PopupMenuButton<LibrarySort>(
      tooltip: 'Сортировка',
      initialValue: sort,
      icon: const Icon(Icons.sort),
      onSelected: _sortBy,
      itemBuilder:
          (_) => [
            for (final value in LibrarySort.values)
              PopupMenuItem(value: value, child: Text(value.label)),
          ],
    ),
  ];

  Widget get librarySearch => Padding(
    padding: const EdgeInsets.all(16),
    child: TextField(
      controller: searchController,
      onChanged: (_) => _rebuild(),
      decoration: InputDecoration(
        labelText: 'Поиск по названию или #тегу',
        prefixIcon: const Icon(Icons.search),
        suffixIcon:
            searchController.text.isEmpty
                ? null
                : IconButton(
                  tooltip: 'Очистить поиск',
                  onPressed: () {
                    searchController.clear();
                    _rebuild();
                  },
                  icon: const Icon(Icons.clear),
                ),
        border: const OutlineInputBorder(),
      ),
    ),
  );

  Widget get tagFilterButton => Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: TextButton.icon(
        icon: const Icon(Icons.filter_list),
        label: Text(
          hasTagFilters
              ? 'Теги (${_tagFilter.common.length + _tagFilter.personal.length})'
              : 'Фильтры по тегам',
        ),
        onPressed: _selectTags,
      ),
    ),
  );

  Widget libraryTitle(Map<String, dynamic> item) => Wrap(
    spacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(item['title']?.toString() ?? 'Без названия'),
      if (library.isNew(item))
        Text(
          'Новое',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
    ],
  );

  Widget get downloadButton => FloatingActionButton(
    tooltip: notes ? 'Скачать все ноты' : 'Скачать всю музыку',
    onPressed: () async {
      await showDialog<void>(
        context: context,
        builder:
            (_) => LibraryDownloadDialog(
              downloads: downloads,
              works: library.works(notes: notes),
              notes: notes,
            ),
      );
      if (mounted) await refreshOffline();
    },
    child: const Icon(Icons.download),
  );

  @override
  void dispose() {
    CatalogPins.keys.removeListener(_rebuild);
    library.removeListener(_rebuild);
    downloads.removeListener(_downloadProgress);
    collections.removeListener(_collectionsChanged);
    searchController.dispose();
    super.dispose();
  }
}
