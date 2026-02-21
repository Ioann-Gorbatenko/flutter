// lib/screens/music_screen.dart
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_application_1/screens/music_details_screen.dart';
import 'package:flutter_application_1/services/yandex_disk_service.dart';

class MusicScreen extends StatefulWidget {
  @override
  State<MusicScreen> createState() => _MusicScreenState();
}

class _MusicScreenState extends State<MusicScreen>
    with SingleTickerProviderStateMixin {
  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _originalItems = [];
  bool _isLoadingJson = false;
  String _searchQuery = '';

  int _downloadedCount = 0;
  int _totalCount = 0;

  late AnimationController _rotationController;

  // 🔥 Исправлен URL — именно тот, что содержит library.json
  final String _jsonPublicUrl = "https://disk.yandex.ru/d/2VqiMia3NJhzlQ";
  final String _jsonPublicName = "library.json";

  @override
  void initState() {
    super.initState();
    _rotationController = AnimationController(
      vsync: this,
      duration: Duration(seconds: 2),
    )..repeat();
    _loadCachedItems();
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

  Future<void> _fetchFromDisk() async {
    setState(() => _isLoadingJson = true);
    try {
      final jsonStr = await _loadJsonFromYandexDisk();
      final data = jsonDecode(jsonStr)['items'] as List?;
      if (data == null) throw Exception('items not found');

      final List<Map<String, dynamic>> items =
          data
              .map((e) => e as Map<dynamic, dynamic>)
              .map((e) => e.map((k, v) => MapEntry(k.toString(), v)))
              .toList();

      items.sort((a, b) {
        String titleA = (a['title'] as String?)?.trim() ?? '';
        String titleB = (b['title'] as String?)?.trim() ?? '';
        return titleA.toLowerCase().compareTo(titleB.toLowerCase());
      });

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('cachedLibrary', jsonEncode(data));

      if (mounted) {
        setState(() {
          _originalItems = items;
          _items = List.from(items);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Ошибка загрузки музыки: $e')));
      }
    } finally {
      if (mounted) setState(() => _isLoadingJson = false);
    }
  }

  Future<void> _loadCachedItems() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString('cachedLibrary');
    if (cached != null) {
      try {
        final data = jsonDecode(cached) as List?;
        if (data == null) return;

        final List<Map<String, dynamic>> items =
            data
                .map((e) => e as Map<dynamic, dynamic>)
                .map((e) => e.map((k, v) => MapEntry(k.toString(), v)))
                .toList();

        items.sort((a, b) {
          String titleA = (a['title'] as String?)?.trim() ?? '';
          String titleB = (b['title'] as String?)?.trim() ?? '';
          return titleA.toLowerCase().compareTo(titleB.toLowerCase());
        });

        if (mounted) {
          setState(() {
            _originalItems = items;
            _items = List.from(items);
          });
        }
      } catch (e) {
        print('Ошибка парсинга кэша: $e');
      }
    }
  }

  List<Map<String, dynamic>> _collectAllAudioItems() {
    final List<Map<String, dynamic>> audioItems = [];
    for (final item in _originalItems) {
      final audioList = item['audio'];
      if (audioList is List) {
        for (final a in audioList) {
          if (a is Map && a.containsKey('url') && a['url'] is String) {
            final url = (a['url'] as String).trim();
            if (url.isNotEmpty) {
              audioItems.add({
                'itemTitle': item['title'] ?? item['id'],
                'itemID': item['id'],
                ...a,
                'url': url,
              });
            }
          }
        }
      }
    }
    return audioItems;
  }

  Future<void> _downloadAllAudio() async {
    final audioItems = _collectAllAudioItems();
    if (audioItems.isEmpty) return;

    final dir = await getApplicationDocumentsDirectory();
    final audioDir = Directory('${dir.path}/audio');
    await audioDir.create(recursive: true);

    int total = audioItems.length;
    int completed = 0;
    List<String> errors = [];

    // Устанавливаем прогресс
    if (mounted) {
      setState(() {
        _totalCount = total;
        _downloadedCount = 0;
      });
    }

    for (final a in audioItems) {
      final url = a['url'] as String;
      final itemId = a['itemID'] as String? ?? 'unknown_item';
      final audioId = a['id'] as String? ?? 'unknown_audio';
      final fileName = '${itemId}_$audioId.mp3';

      final file = File('${audioDir.path}/$fileName');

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
        final bytes = await YandexDiskService.downloadFileBytes(url);
        await file.writeAsBytes(bytes);
      } catch (e) {
        errors.add(
          '«${a['title'] ?? audioId}»: ${e.toString().split('\n').first}',
        );
      }

      completed++;
      if (mounted) {
        setState(() {
          _downloadedCount = completed;
        });
      }
    }

    // Сброс прогресса после завершения
    if (mounted) {
      setState(() {
        _totalCount = 0;
        _downloadedCount = 0;
      });
    }

    String message = 'Аудио загружено: $completed/$total';
    if (errors.isNotEmpty) {
      message += '\nОшибки: ${errors.length}';
    }
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _filter(String query) {
    setState(() {
      _searchQuery = query.toLowerCase();
      if (query.isEmpty) {
        _items = List.from(_originalItems);
      } else if (query.startsWith('#')) {
        final tag = query.substring(1);
        _items =
            _originalItems.where((item) {
              final tags = List<String>.from(item['tags'] ?? []);
              return tags.any((t) => t.toLowerCase().contains(tag));
            }).toList();
      } else {
        _items =
            _originalItems.where((item) {
              return (item['title'] as String?)?.toLowerCase().contains(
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
      appBar: AppBar(title: Text('Музыка')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              onChanged: _filter,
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
                    : _items.isEmpty
                    ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Text(
                          _searchQuery.isNotEmpty
                              ? 'По вашему запросу ничего не найдено.'
                              : 'Нажмите на кнопку ниже, чтобы загрузить список композиций.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 16),
                        ),
                      ),
                    )
                    : ListView.builder(
                      itemCount: _items.length,
                      itemBuilder: (_, i) {
                        final item = _items[i];
                        final audio = item['audio'];
                        final hasAudio = audio is List && audio.isNotEmpty;

                        return ListTile(
                          title: Text(item['title'] ?? 'Без названия'),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if ((item['tags'] ?? []).isNotEmpty)
                                Text((item['tags'] as List).join(', ')),
                              if (!hasAudio)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    'Аудио отсутствует',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey,
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          trailing: Icon(
                            hasAudio ? Icons.music_note : Icons.music_off,
                            color:
                                hasAudio
                                    ? Theme.of(context).primaryColor
                                    : Colors.grey,
                          ),
                          onTap:
                              hasAudio
                                  ? () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder:
                                            (_) =>
                                                MusicDetailsScreen(item: item),
                                      ),
                                    );
                                  }
                                  : null,
                        );
                      },
                    ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          await _fetchFromDisk();
          if (mounted && _originalItems.isNotEmpty) {
            await _downloadAllAudio();
          }
        },
        child: Icon(_items.isEmpty ? Icons.download : Icons.refresh),
      ),
    );
  }
}
