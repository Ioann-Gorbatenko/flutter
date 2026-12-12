import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/audio_cache_service.dart';
import '../services/catalog_availability.dart';
import '../services/pdf_cache_service.dart';
import 'pdf_viewer_screen.dart';

class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key});

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  late Future<List<_Download>> _downloads = _load();
  bool _deleting = false;

  Future<List<_Download>> _load() async {
    final directory = await getApplicationDocumentsDirectory();
    final prefs = await SharedPreferences.getInstance();
    final names = _catalogNames(prefs.getString('cachedLibrary'));
    final downloads = <_Download>[];
    for (final (folder, extension) in [('pdf', '.pdf'), ('audio', '.mp3')]) {
      final source = Directory('${directory.path}/$folder');
      if (!await source.exists()) continue;
      await for (final entry in source.list(followLinks: false)) {
        if (entry is! File || !entry.path.toLowerCase().endsWith(extension))
          continue;
        final name = entry.uri.pathSegments.last;
        final isPdf = folder == 'pdf';
        final legacy = isPdf && PdfCacheService.isLegacy(name);
        final title =
            names[name] ??
            (isPdf && !legacy
                ? prefs.getString(PdfCacheService.titleKey(name)) ?? 'Партитура'
                : name.substring(0, name.length - extension.length));
        try {
          downloads.add(
            _Download(entry, title, await entry.length(), isPdf, legacy),
          );
        } on FileSystemException {
          // A legacy audio file can be renamed while the list is being read.
        }
      }
    }
    downloads.sort(
      (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
    );
    return downloads;
  }

  Map<String, String> _catalogNames(String? catalogue) {
    final names = <String, String>{};
    try {
      final items = jsonDecode(catalogue ?? '[]') as List;
      for (final item in items.whereType<Map<String, dynamic>>()) {
        final title =
            (item['title'] ?? item['id'] ?? 'Без названия').toString();
        final pdfName = CatalogAvailability.pdfFileName(item);
        if (pdfName != null) names[pdfName] = title;
        final tracks = item['audio'];
        if (tracks is! List) continue;
        for (final track in tracks.whereType<Map<String, dynamic>>()) {
          final url = track['url'];
          if (url is! String || url.trim().isEmpty) continue;
          final trackTitle = track['title']?.toString();
          final label =
              trackTitle == null || trackTitle.isEmpty || trackTitle == title
                  ? title
                  : '$title · $trackTitle';
          names[AudioCacheService.fileName(url)] = label;
          for (final legacy in AudioCacheService.legacyNames(
            item['id'],
            title,
            track['id'],
          )) {
            names[legacy] = label;
          }
        }
      }
    } on FormatException {
      return names;
    } on TypeError {
      return names;
    }
    return names;
  }

  Future<void> _delete(List<_Download> downloads, {String? group}) async {
    if (_deleting) return;
    setState(() => _deleting = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder:
            (context) => AlertDialog(
              title: Text(
                group == null
                    ? 'Удалить скачанный файл?'
                    : 'Очистить раздел «$group»?',
              ),
              content: Text(
                group == null
                    ? '«${downloads.single.title}» можно будет скачать снова.'
                    : 'Скачанные файлы этой группы будут удалены с устройства. Их можно будет скачать снова.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Отмена'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Удалить'),
                ),
              ],
            ),
      );
      if (confirmed != true) return;
      var failures = 0;
      final prefs = await SharedPreferences.getInstance();
      for (final download in downloads) {
        try {
          if (await download.file.exists()) await download.file.delete();
          if (download.isPdf && !download.legacy) {
            await prefs.remove(
              PdfCacheService.titleKey(download.file.uri.pathSegments.last),
            );
          }
        } on FileSystemException {
          failures++;
        }
      }
      if (mounted && failures > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              group == null
                  ? 'Не удалось удалить файл'
                  : 'Не удалось удалить файлов: $failures',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _deleting = false;
          _downloads = _load();
        });
      }
    }
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes Б';
    final format = NumberFormat('0.#', 'ru_RU');
    if (bytes < 1024 * 1024) return '${format.format(bytes / 1024)} КБ';
    return '${format.format(bytes / (1024 * 1024))} МБ';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Скачанные материалы')),
      body: FutureBuilder<List<_Download>>(
        future: _downloads,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: TextButton(
                onPressed: () => setState(() => _downloads = _load()),
                child: const Text('Не удалось прочитать файлы. Повторить'),
              ),
            );
          }
          final downloads = snapshot.data;
          if (downloads == null)
            return const Center(child: CircularProgressIndicator());
          if (downloads.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Скачанные ноты и записи появятся здесь.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          final total = downloads.fold<int>(0, (sum, item) => sum + item.size);
          return ListView(
            children: [
              ListTile(title: Text('Всего занято ${_formatSize(total)}')),
              for (final (label, isPdf) in [('Ноты', true), ('Музыка', false)])
                _group(
                  label,
                  downloads.where((file) => file.isPdf == isPdf).toList(),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _group(String label, List<_Download> files) {
    final total = files.fold<int>(0, (sum, item) => sum + item.size);
    return ExpansionTile(
      key: PageStorageKey(label),
      initiallyExpanded: files.isNotEmpty,
      title: Row(
        children: [
          Expanded(child: Text(label)),
          if (files.isNotEmpty)
            IconButton(
              tooltip:
                  label == 'Ноты' ? 'Очистить все ноты' : 'Очистить всю музыку',
              onPressed: _deleting ? null : () => _delete(files, group: label),
              icon: const Icon(Icons.delete_sweep_outlined),
            ),
        ],
      ),
      subtitle: Text(
        files.isEmpty
            ? 'Нет скачанных файлов'
            : '${files.length} · ${_formatSize(total)}',
      ),
      children: [
        for (final file in files)
          ListTile(
            leading: Icon(
              file.isPdf
                  ? Icons.picture_as_pdf_outlined
                  : Icons.audio_file_outlined,
            ),
            title: Text(file.title),
            subtitle: Text(
              file.legacy
                  ? 'Старая копия · ${_formatSize(file.size)}'
                  : _formatSize(file.size),
            ),
            onTap:
                _deleting || !file.isPdf
                    ? null
                    : () {
                      Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder:
                              (_) => PDFViewerScreen(
                                pdfPath: file.file.path,
                                title: file.title,
                                audioTracks: const [],
                              ),
                        ),
                      );
                    },
            trailing: IconButton(
              tooltip: 'Удалить скачанный файл',
              onPressed: _deleting ? null : () => _delete([file]),
              icon: const Icon(Icons.delete_outline),
            ),
          ),
      ],
    );
  }
}

class _Download {
  const _Download(this.file, this.title, this.size, this.isPdf, this.legacy);

  final File file;
  final String title;
  final int size;
  final bool isPdf;
  final bool legacy;
}
