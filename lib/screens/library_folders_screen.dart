import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/catalog_availability.dart';
import '../services/catalog_pins.dart';
import '../services/library_collections.dart';
import '../services/library_downloads.dart';
import '../services/music_library_repository.dart';
import '../services/pdf_cache_service.dart';
import '../services/pdf_sequence.dart';
import '../services/user_error_message.dart';
import 'library_collection_dialogs.dart';
import 'library_download_dialog.dart';
import 'open_library_score.dart';
import 'pdf_viewer_screen.dart';

Map<String, Map<String, dynamic>> _indexed(MusicLibraryRepository library) => {
  for (final item in library.items) CatalogPins.keyFor(item): item,
};

class LibraryFoldersScreen extends StatefulWidget {
  const LibraryFoldersScreen({super.key, required this.offline});

  final CatalogAvailability offline;

  @override
  State<LibraryFoldersScreen> createState() => _LibraryFoldersScreenState();
}

class _LibraryFoldersScreenState extends State<LibraryFoldersScreen> {
  late CatalogAvailability _offline = widget.offline;

  @override
  Widget build(BuildContext context) {
    final collections = context.watch<LibraryCollections>();
    final items = _indexed(context.watch<MusicLibraryRepository>());
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonalIcon(
              onPressed: () => editLibraryFolder(context, collections),
              icon: const Icon(Icons.create_new_folder_outlined),
              label: const Text('Новая папка'),
            ),
          ),
        ),
        Expanded(
          child:
              collections.folders.isEmpty
                  ? const Center(
                    child: Text('Папок пока нет. Создайте первую подборку.'),
                  )
                  : ListView(
                    children: [
                      for (final folder in collections.folders)
                        Card(
                          child: ListTile(
                            leading: Icon(
                              libraryFolderIcons[folder.icon] ??
                                  Icons.folder_outlined,
                              color: Color(folder.color),
                            ),
                            title: Text(folder.name),
                            subtitle: Builder(
                              builder: (_) {
                                final works =
                                    folder.works
                                        .map((key) => items[key])
                                        .whereType<Map<String, dynamic>>()
                                        .toList();
                                final plan = LibraryDownloadPlan.all(
                                  works,
                                  _offline,
                                );
                                return Text(
                                  'Произведений: ${folder.works.length} · Офлайн: ${plan.available} из ${plan.total} файлов',
                                );
                              },
                            ),
                            trailing: _FolderMenu(
                              folder: folder,
                              collections: collections,
                            ),
                            onTap: () async {
                              await Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder:
                                      (_) =>
                                          LibraryFolderDetails(id: folder.id),
                                ),
                              );
                              if (!context.mounted) return;
                              try {
                                final offline =
                                    await CatalogAvailability.read();
                                if (mounted) setState(() => _offline = offline);
                              } catch (error) {
                                debugPrint(
                                  'Could not read folder availability: $error',
                                );
                              }
                            },
                          ),
                        ),
                    ],
                  ),
        ),
      ],
    );
  }

  @override
  void didUpdateWidget(covariant LibraryFoldersScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.offline != oldWidget.offline) _offline = widget.offline;
  }
}

class _FolderMenu extends StatelessWidget {
  const _FolderMenu({
    required this.folder,
    required this.collections,
    this.closeAfterDelete = false,
  });

  final MusicFolder folder;
  final LibraryCollections collections;
  final bool closeAfterDelete;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: 'Действия с папкой',
    itemBuilder:
        (_) => const [
          PopupMenuItem(value: 'edit', child: Text('Настроить')),
          PopupMenuItem(value: 'copy', child: Text('Создать копию')),
          PopupMenuItem(value: 'delete', child: Text('Удалить папку')),
        ],
    onSelected: (action) async {
      switch (action) {
        case 'edit':
          await editLibraryFolder(context, collections, folder);
        case 'copy':
          await saveLibraryChange(
            context,
            () => collections.copyFolder(folder.id),
          );
        case 'delete':
          final agreed = await confirmLibraryAction(
            context,
            'Удалить папку «${folder.name}»?',
            'Произведения и скачанные файлы останутся в библиотеке.',
          );
          if (!agreed || !context.mounted) return;
          final navigator = Navigator.of(context);
          final route = ModalRoute.of(context);
          await saveLibraryChange(
            context,
            () => collections.deleteFolder(folder.id),
          );
          if (navigator.mounted &&
              route?.isCurrent == true &&
              closeAfterDelete &&
              collections.folder(folder.id) == null)
            navigator.pop();
      }
    },
  );
}

class LibraryFolderDetails extends StatefulWidget {
  const LibraryFolderDetails({super.key, required this.id});
  final String id;

  @override
  State<LibraryFolderDetails> createState() => _FolderDetailsState();
}

class _FolderDetailsState extends State<LibraryFolderDetails> {
  bool _preparing = false;
  bool _reordering = false;

  Future<void> _add(
    MusicFolder folder,
    LibraryCollections collections,
    MusicLibraryRepository library,
  ) async {
    final selected = await pickFolderWorks(context, folder, library);
    if (mounted && selected != null) {
      await saveLibraryChange(
        context,
        () => collections.addWorks(folder.id, selected),
      );
    }
  }

  Future<void> _downloads(
    List<Map<String, dynamic>> items, {
    required bool onlyNotes,
  }) async {
    final downloads = context.read<LibraryDownloads>();
    await showDialog<void>(
      context: context,
      builder:
          (_) => LibraryDownloadDialog(
            downloads: downloads,
            works: items,
            notes: true,
            includeAudio: !onlyNotes,
            scope: 'folder:${widget.id}:$onlyNotes',
            showPreviousResult: !onlyNotes,
          ),
    );
  }

  Future<void> _openAll(
    MusicFolder folder,
    Map<String, Map<String, dynamic>> indexed,
  ) async {
    if (_preparing) return;
    setState(() => _preparing = true);
    try {
      final collection = context.read<LibraryCollections>();
      final missing = <Map<String, dynamic>>[];
      final excluded = <String>[];
      final available = <String, File>{};
      for (final key in folder.works) {
        final item = indexed[key];
        if (item == null || CatalogAvailability.pdfFileName(item) == null) {
          excluded.add(item?['title']?.toString() ?? collection.titleFor(key));
          continue;
        }
        final file = await PdfCacheService.cachedFile(item);
        if (file == null) {
          missing.add(item);
        } else {
          available[key] = file;
        }
      }
      if (!mounted) return;
      if (missing.isNotEmpty || excluded.isNotEmpty) {
        final choice = await showDialog<String>(
          context: context,
          builder:
              (context) => AlertDialog(
                scrollable: true,
                title: Text(
                  missing.isNotEmpty
                      ? 'Некоторые ноты ещё не скачаны'
                      : 'Часть произведений без доступного PDF',
                ),
                content: Text(
                  [
                    'Доступно: ${available.length} из ${folder.works.length}',
                    if (missing.isNotEmpty) 'Не скачано: ${missing.length}',
                    if (excluded.isNotEmpty)
                      'Нет PDF в каталоге: ${excluded.join(', ')}',
                  ].join('\n'),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Отмена'),
                  ),
                  if (available.isNotEmpty)
                    TextButton(
                      onPressed: () => Navigator.pop(context, 'available'),
                      child: const Text('Открыть доступные'),
                    ),
                  if (missing.isNotEmpty)
                    FilledButton(
                      onPressed: () => Navigator.pop(context, 'download'),
                      child: const Text('Скачать недостающее'),
                    ),
                ],
              ),
        );
        if (!mounted || choice == null) return;
        if (choice == 'download') {
          await _downloads(missing, onlyNotes: true);
          if (!mounted) return;
          var stillMissing = 0;
          for (final item in missing) {
            final file = await PdfCacheService.cachedFile(item);
            if (file != null) {
              available[CatalogPins.keyFor(item)] = file;
            } else {
              stillMissing++;
            }
          }
          if (stillMissing > 0) return;
        }
      }
      if (!mounted || available.isEmpty) return;
      final scores = <PdfScore>[];
      final broken = <String>[];
      for (final key in folder.works) {
        final file = available[key];
        if (file == null) continue;
        final title =
            indexed[key]?['title']?.toString() ?? collection.titleFor(key);
        try {
          scores.add(
            PdfScore(title, file.path, await PdfDevice.ratios(file.path)),
          );
        } catch (error) {
          debugPrint('Could not prepare PDF in folder: $error');
          broken.add(title);
        }
      }
      if (!mounted) return;
      if (broken.isNotEmpty) {
        final proceed = await showDialog<bool>(
          context: context,
          builder:
              (context) => AlertDialog(
                scrollable: true,
                title: const Text('Не удалось прочитать некоторые ноты'),
                content: Text(broken.join('\n')),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Закрыть'),
                  ),
                  if (scores.isNotEmpty)
                    FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Открыть доступные'),
                    ),
                ],
              ),
        );
        if (!mounted || proceed != true) return;
      }
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder:
              (_) => PDFViewerScreen.sequence(
                title: folder.name,
                sequence: PdfSequence(scores),
              ),
        ),
      );
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              userErrorMessage(error, 'Не удалось подготовить ноты'),
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final collections = context.watch<LibraryCollections>();
    final library = context.watch<MusicLibraryRepository>();
    final folder = collections.folder(widget.id);
    if (folder == null)
      return const Scaffold(body: Center(child: Text('Папка удалена')));
    final indexed = _indexed(library);
    final items =
        folder.works
            .map((key) => indexed[key])
            .whereType<Map<String, dynamic>>()
            .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(folder.name),
        actions: [
          _FolderMenu(
            folder: folder,
            collections: collections,
            closeAfterDelete: true,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _add(folder, collections, library),
                  icon: const Icon(Icons.add),
                  label: const Text('Добавить произведения'),
                ),
                if (items.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed:
                        _preparing
                            ? null
                            : () => _downloads(items, onlyNotes: false),
                    icon: const Icon(Icons.download),
                    label: const Text('Скачать материалы'),
                  ),
                if (folder.works.isNotEmpty && PdfDevice.supported)
                  FilledButton.icon(
                    onPressed:
                        _preparing ? null : () => _openAll(folder, indexed),
                    icon: const Icon(Icons.menu_book_outlined),
                    label: const Text('Открыть все ноты'),
                  ),
              ],
            ),
          ),
          if (_preparing) const LinearProgressIndicator(),
          Expanded(
            child:
                folder.works.isEmpty
                    ? const Center(
                      child: Text('Добавьте произведения в папку.'),
                    )
                    : ReorderableListView.builder(
                      buildDefaultDragHandles: false,
                      onReorder: (from, to) async {
                        if (_reordering) return;
                        _reordering = true;
                        try {
                          await saveLibraryChange(
                            context,
                            () => collections.reorder(folder.id, from, to),
                          );
                        } finally {
                          _reordering = false;
                        }
                      },
                      itemCount: folder.works.length,
                      itemBuilder: (context, index) {
                        final key = folder.works[index];
                        final item = indexed[key];
                        final hasNotes =
                            item != null &&
                            CatalogAvailability.pdfFileName(item) != null;
                        return ListTile(
                          key: ValueKey(key),
                          leading: ReorderableDragStartListener(
                            index: index,
                            child: const Icon(Icons.drag_handle),
                          ),
                          title: Text(
                            item?['title']?.toString() ??
                                collections.titleFor(key),
                          ),
                          subtitle:
                              item == null
                                  ? const Text('Временно нет в каталоге')
                                  : !hasNotes
                                  ? const Text('Нет партитуры')
                                  : null,
                          onTap:
                              hasNotes
                                  ? () => openLibraryScore(context, item)
                                  : null,
                          trailing: IconButton(
                            tooltip: 'Убрать из папки',
                            icon: const Icon(Icons.remove_circle_outline),
                            onPressed:
                                () => saveLibraryChange(
                                  context,
                                  () => collections.removeWork(folder.id, key),
                                ),
                          ),
                        );
                      },
                    ),
          ),
        ],
      ),
    );
  }
}
