import '../services/catalog_availability.dart';
import '../services/catalog_pins.dart';
import 'catalog_indicators.dart';
import '../services/user_error_message.dart';
import 'choir_basics_screen.dart';
import 'help_screen.dart';
// lib/screens/sheet_music_screen.dart
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import '../services/pdf_cache_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_application_1/screens/pdf_viewer_screen.dart';
import 'package:flutter_application_1/services/yandex_disk_service.dart';

class SheetMusicScreen extends StatefulWidget {
  @override
  _SheetMusicScreenState createState() => _SheetMusicScreenState();
}

class _SheetMusicScreenState extends State<SheetMusicScreen>
    with SingleTickerProviderStateMixin {
  List<Map<String, dynamic>> _notes = [];
  List<Map<String, dynamic>> _originalNotes = [];
  bool _isLoadingJson = false;
  String _searchQuery = '';

  int _downloadedCount = 0;
  int _totalCount = 0;

  CatalogAvailability _offline = const CatalogAvailability();

  late AnimationController _rotationController;

  // 🔥 Убраны лишние пробелы в URL
  final String _jsonPublicUrl = "https://disk.yandex.ru/d/2VqiMia3NJhzlQ";
  final String _jsonPublicName = "library.json";

  @override
  void initState() {
    super.initState();
    _rotationController = AnimationController(
      vsync: this,
      duration: Duration(seconds: 2),
    )..repeat();
    _loadCachedNotes();
    CatalogPins.keys.addListener(_pinsChanged);
    _loadPins();
    _refreshOffline();
  }

  void _pinsChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadPins() async {
    try {
      await CatalogPins.load();
    } catch (error) {
      debugPrint('Could not read library pins: $error');
    }
  }

  Future<void> _refreshOffline() async {
    try {
      final status = await CatalogAvailability.read();
      if (mounted) setState(() => _offline = status);
    } catch (error) {
      debugPrint('Could not scan offline files: $error');
    }
  }

  @override
  void dispose() {
    CatalogPins.keys.removeListener(_pinsChanged);
    _rotationController.dispose();
    super.dispose();
  }

  Future<String> _loadJsonFromYandexDisk() async {
    final bytes = await YandexDiskService.fetchFileFromFolder(
      _jsonPublicUrl,
      _jsonPublicName,
    );
    return utf8.decode(bytes);
  }

  Future<bool> _fetchAndDownloadNotesFromDisk() async {
    setState(() => _isLoadingJson = true);
    try {
      final jsonStr = await _loadJsonFromYandexDisk();
      final data = jsonDecode(jsonStr)['items'] as List?;
      if (data == null) throw Exception('items not found in JSON');

      final List<Map<String, dynamic>> allItems =
          data
              .map((e) => e as Map<dynamic, dynamic>)
              .map((e) => e.map((k, v) => MapEntry(k.toString(), v)))
              .toList();

      final List<Map<String, dynamic>> notes =
          allItems
              .where((e) => (e['pdfUrl'] as String?)?.isNotEmpty == true)
              .toList();

      notes.sort((a, b) {
        String titleA = (a['title'] as String?)?.trim() ?? '';
        String titleB = (b['title'] as String?)?.trim() ?? '';
        return titleA.toLowerCase().compareTo(titleB.toLowerCase());
      });

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('cachedLibrary', jsonEncode(data));

      if (mounted) {
        setState(() {
          _originalNotes = notes;
          _notes = List.from(notes);
        });
      }
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(userErrorMessage(e, 'Не удалось обновить ноты')),
          ),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _isLoadingJson = false);
    }
  }

  Future<void> _loadCachedNotes() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString('cachedLibrary');
    if (cached != null) {
      try {
        final data = jsonDecode(cached) as List?;
        if (data == null) return;

        final List<Map<String, dynamic>> allItems =
            data
                .map((e) => e as Map<dynamic, dynamic>)
                .map((e) => e.map((k, v) => MapEntry(k.toString(), v)))
                .toList();

        final List<Map<String, dynamic>> notes =
            allItems
                .where((e) => (e['pdfUrl'] as String?)?.isNotEmpty == true)
                .toList();

        notes.sort((a, b) {
          String titleA = (a['title'] as String?)?.trim() ?? '';
          String titleB = (b['title'] as String?)?.trim() ?? '';
          return titleA.toLowerCase().compareTo(titleB.toLowerCase());
        });

        if (mounted) {
          setState(() {
            _originalNotes = notes;
            _notes = List.from(notes);
          });
        }
      } catch (e) {
        print('Ошибка парсинга кэша: $e');
      }
    }
  }

  Future<void> _openPDF(Map<String, dynamic> note) async {
    final pdfUrl = (note['pdfUrl'] as String?)?.trim();
    if (pdfUrl == null || pdfUrl.isEmpty) return;

    final title = note['title'] as String? ?? note['id'].toString();

    // Получаем аудиотреки из ноты
    final audioTracks =
        (note['audio'] as List?)
            ?.map((e) => e as Map<String, dynamic>)
            .toList() ??
        [];

    final navigator = Navigator.of(context);
    final loading = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder:
          (context) => PopScope(
            canPop: false,
            child: AlertDialog(
              scrollable: true,
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor:
                            Theme.of(context).colorScheme.primaryContainer,
                        foregroundColor:
                            Theme.of(context).colorScheme.onPrimaryContainer,
                        child: const Icon(Icons.picture_as_pdf_outlined),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Открываем ноты',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(title, style: Theme.of(context).textTheme.bodyMedium),
                  const SizedBox(height: 16),
                  const LinearProgressIndicator(
                    borderRadius: BorderRadius.all(Radius.circular(4)),
                    semanticsLabel: 'Открываем партитуру',
                  ),
                ],
              ),
            ),
          ),
    );
    navigator.push(loading);
    File? file;
    try {
      file = await PdfCacheService.getFile(note);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(userErrorMessage(error, 'Не удалось открыть ноты')),
          ),
        );
      }
    } finally {
      if (loading.isActive) navigator.removeRoute(loading);
    }

    if (!mounted || file == null) return;
    final path = file.path;
    await navigator.push<void>(
      MaterialPageRoute(
        builder:
            (_) => PDFViewerScreen(
              pdfPath: path,
              title: title,
              audioTracks: audioTracks,
              itemId: note['id'],
            ),
      ),
    );
    if (mounted) await _refreshOffline();
  }

  Future<void> _downloadAllPDFs() async {
    if (_originalNotes.isEmpty) return;

    int total = _originalNotes.length;
    int completed = 0;
    var failures = 0;
    Object? firstError;

    // Включаем прогресс-индикатор на основном экране
    if (mounted) {
      setState(() {
        _totalCount = total;
        _downloadedCount = 0;
      });
    }

    for (final note in _originalNotes) {
      try {
        await PdfCacheService.getFile(note);
      } catch (e) {
        failures++;
        firstError ??= e;
      }

      completed++;
      if (mounted) {
        setState(() {
          _downloadedCount = completed;
        });
      }
    }

    // Сброс после завершения
    if (mounted) {
      setState(() {
        _totalCount = 0;
        _downloadedCount = 0;
      });
    }

    final summary =
        'Загружено файлов с нотами: ${completed - failures} из $total';
    final message =
        firstError == null
            ? summary
            : '$summary. ${userErrorMessage(firstError, 'Не удалось скачать все файлы')}';
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _filterNotes(String query) {
    setState(() {
      _searchQuery = query.toLowerCase();
      if (query.isEmpty) {
        _notes = List.from(_originalNotes);
      } else if (query.startsWith('#')) {
        final tag = query.substring(1);
        _notes =
            _originalNotes.where((note) {
              final tags = List<String>.from(note['tags'] ?? []);
              return tags.any((t) => t.toLowerCase().contains(tag));
            }).toList();
      } else {
        _notes =
            _originalNotes.where((note) {
              return (note['title'] as String?)?.toLowerCase().contains(
                    _searchQuery,
                  ) ??
                  false;
            }).toList();
      }
    });
  }

  String _getSearchLabel() {
    if (_searchQuery.isEmpty) return 'Поиск';
    if (_searchQuery.startsWith('#')) return 'Поиск по тегам';
    return 'Поиск по названию';
  }

  Widget _buildLoadingIndicator() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        RotationTransition(
          turns: _rotationController,
          child: Icon(
            Icons.audiotrack,
            size: 60,
            color: Theme.of(context).primaryColor,
          ),
        ),
        SizedBox(height: 24),
        if (_totalCount > 0)
          Text(
            'Загружено: $_downloadedCount из $_totalCount (${(_downloadedCount / _totalCount * 100).toInt()}%)',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          )
        else
          Text(
            'Подготовка к загрузке...',
            style: TextStyle(fontSize: 16, color: Colors.grey),
          ),
        SizedBox(height: 8),
        Text(
          'Это может занять несколько минут',
          style: TextStyle(fontSize: 14, color: Colors.grey),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDownloading = _isLoadingJson || _totalCount > 0;

    final ordered = CatalogPins.pinnedFirst(_notes);
    final showPinned =
        ordered.isNotEmpty && CatalogPins.isPinned(ordered.first);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ноты'),
        actions: [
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
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              onChanged: _filterNotes,
              enabled: !isDownloading,
              decoration: InputDecoration(
                labelText: _getSearchLabel(),
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
            ),
          ),
          Expanded(
            child:
                isDownloading
                    ? Center(child: _buildLoadingIndicator())
                    : _notes.isEmpty
                    ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Text(
                          _searchQuery.isNotEmpty
                              ? 'По вашему запросу ничего не найдено.'
                              : 'Нажмите на кнопку ниже, чтобы загрузить ноты.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 16),
                        ),
                      ),
                    )
                    : ListView.builder(
                      itemCount: ordered.length + (showPinned ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (showPinned && index == 0)
                          return const CatalogPinnedHeader();
                        final note = ordered[index - (showPinned ? 1 : 0)];
                        return ListTile(
                          title: Text(note['title'] ?? 'Без названия'),
                          subtitle: Text(note['tags']?.join(', ') ?? ''),
                          leading:
                              CatalogPins.isPinned(note)
                                  ? const CatalogPinMark()
                                  : null,
                          titleAlignment: ListTileTitleAlignment.top,
                          trailing:
                              _offline.hasNotes(note)
                                  ? const OfflineMark('Ноты доступны офлайн')
                                  : null,
                          onLongPress: () => toggleCatalogPin(context, note),
                          onTap: () => _openPDF(note),
                        );
                      },
                    ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed:
            isDownloading
                ? null
                : () async {
                  final updated = await _fetchAndDownloadNotesFromDisk();
                  if (updated && mounted && _originalNotes.isNotEmpty) {
                    await _downloadAllPDFs();
                    if (mounted) await _refreshOffline();
                  }
                },
        child: Icon(_notes.isEmpty ? Icons.download : Icons.refresh),
      ),
    );
  }
}
