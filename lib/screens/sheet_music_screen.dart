// lib/screens/sheet_music_screen.dart
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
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
  }

  @override
  void dispose() {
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

  Future<void> _fetchAndDownloadNotesFromDisk() async {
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
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Ошибка загрузки нот: $e')));
      }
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
    final safeTitle = title.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');

    // Получаем аудиотреки из ноты
    final audioTracks =
        (note['audio'] as List?)
            ?.map((e) => e as Map<String, dynamic>)
            .toList() ??
        [];

    final dir = await getApplicationDocumentsDirectory();
    final pdfDir = Directory('${dir.path}/pdf');
    await pdfDir.create(recursive: true);
    final file = File('${pdfDir.path}/$safeTitle.pdf');

    // Показываем диалог загрузки БЕЗ сохранения контекста
    showDialog(
      context: context,
      barrierDismissible: false,
      builder:
          (ctx) => AlertDialog(
            title: Text('Загрузка...'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text('Загружаем "$title"...'),
              ],
            ),
          ),
    );

    try {
      // Загружаем PDF если его нет
      if (!(await file.exists())) {
        final bytes = await YandexDiskService.downloadFileBytes(pdfUrl);
        await file.writeAsBytes(bytes);
      }

      // Закрываем диалог
      Navigator.pop(context);

      // Переходим к просмотру
      if (mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            // MaterialPageRoute для списка → ноты (свайп возврата работает)
            builder:
                (_) => PDFViewerScreen(
                  pdfPath: file.path,
                  title: title,
                  audioTracks: audioTracks,
                ),
          ),
        );
      }
    } catch (e) {
      // Закрываем диалог при ошибке
      Navigator.pop(context);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Не удалось загрузить ноты: ${e.toString().substring(0, 80)}...',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _downloadAllPDFs() async {
    if (_originalNotes.isEmpty) return;

    final dir = await getApplicationDocumentsDirectory();
    final pdfDir = Directory('${dir.path}/pdf');
    await pdfDir.create(recursive: true);

    int total = _originalNotes.length;
    int completed = 0;
    List<String> errors = [];

    // Включаем прогресс-индикатор на основном экране
    if (mounted) {
      setState(() {
        _totalCount = total;
        _downloadedCount = 0;
      });
    }

    for (final note in _originalNotes) {
      final pdfUrl = (note['pdfUrl'] as String?)?.trim();
      if (pdfUrl == null || pdfUrl.isEmpty) {
        completed++;
        continue;
      }

      final title = note['title'] as String? ?? note['id'].toString();
      final safeTitle = title.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
      final file = File('${pdfDir.path}/$safeTitle.pdf');

      if (await file.exists()) {
        completed++;
        if (mounted) {
          setState(() {
            _downloadedCount = completed;
          });
        }
        continue;
      }

      try {
        final bytes = await YandexDiskService.downloadFileBytes(pdfUrl);
        await file.writeAsBytes(bytes);
      } catch (e) {
        errors.add('«$title»: ${e.toString().split('\n').first}');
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

    String message = 'PDF загружено: $completed/$total';
    if (errors.isNotEmpty) {
      message += '\nОшибки: ${errors.length}';
    }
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

    return Scaffold(
      appBar: AppBar(title: Text('Ноты')),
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
                      itemCount: _notes.length,
                      itemBuilder: (context, index) {
                        final note = _notes[index];
                        return ListTile(
                          title: Text(note['title'] ?? 'Без названия'),
                          subtitle: Text(note['tags']?.join(', ') ?? ''),
                          onTap: () => _openPDF(note),
                        );
                      },
                    ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          await _fetchAndDownloadNotesFromDisk();
          if (mounted && _originalNotes.isNotEmpty) {
            await _downloadAllPDFs();
          }
        },
        child: Icon(_notes.isEmpty ? Icons.download : Icons.refresh),
      ),
    );
  }
}
