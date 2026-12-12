import '../services/catalog_availability.dart';
import '../services/catalog_pins.dart';
import 'catalog_indicators.dart';
import '../services/user_error_message.dart';
import 'help_screen.dart';
// lib/screens/music_screen.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import '../services/audio_cache_service.dart';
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

  CatalogAvailability _offline = const CatalogAvailability();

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

  Future<bool> _fetchFromDisk() async {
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
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(userErrorMessage(e, 'Не удалось обновить музыку')),
          ),
        );
      }
      return false;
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
                ...a,
                'itemTitle': item['title'] ?? item['id'],
                'itemID': item['id'],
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

    int total = audioItems.length;
    int completed = 0;
    var failures = 0;
    Object? firstError;

    // Устанавливаем прогресс
    if (mounted) {
      setState(() {
        _totalCount = total;
        _downloadedCount = 0;
      });
    }

    for (final a in audioItems) {
      final url = a['url'] as String;
      final audioId = a['id'];
      try {
        await AudioCacheService.getAudioFile(
          url,
          legacy: AudioCacheService.legacyNames(
            a['itemID'],
            a['itemTitle'],
            audioId,
          ),
        );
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

    // Сброс прогресса после завершения
    if (mounted) {
      setState(() {
        _totalCount = 0;
        _downloadedCount = 0;
      });
    }

    final summary = 'Загружено записей: ${completed - failures} из $total';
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

    final ordered = CatalogPins.pinnedFirst(_items);
    final showPinned =
        ordered.isNotEmpty && CatalogPins.isPinned(ordered.first);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Музыка'),
        actions: const [HelpButton(HelpTopic.music)],
      ),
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
                      itemCount: ordered.length + (showPinned ? 1 : 0),
                      itemBuilder: (_, i) {
                        if (showPinned && i == 0)
                          return const CatalogPinnedHeader();
                        final item = ordered[i - (showPinned ? 1 : 0)];
                        final offlineStatus = _offline.musicStatus(item);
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
                                      color:
                                          Theme.of(
                                            context,
                                          ).colorScheme.onSurfaceVariant,
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          leading:
                              CatalogPins.isPinned(item)
                                  ? const CatalogPinMark()
                                  : null,
                          titleAlignment: ListTileTitleAlignment.top,
                          trailing:
                              offlineStatus == null
                                  ? null
                                  : OfflineMark(offlineStatus),
                          onLongPress: () => toggleCatalogPin(context, item),
                          onTap:
                              hasAudio
                                  ? () async {
                                    await Navigator.of(context).push<void>(
                                      MaterialPageRoute(
                                        builder:
                                            (_) =>
                                                MusicDetailsScreen(item: item),
                                      ),
                                    );
                                    if (mounted) await _refreshOffline();
                                  }
                                  : null,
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
                  final updated = await _fetchFromDisk();
                  if (updated && mounted && _originalItems.isNotEmpty) {
                    await _downloadAllAudio();
                    if (mounted) await _refreshOffline();
                  }
                },
        child: Icon(_items.isEmpty ? Icons.download : Icons.refresh),
      ),
    );
  }
}
