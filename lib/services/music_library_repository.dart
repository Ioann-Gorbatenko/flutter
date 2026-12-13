import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catalog_availability.dart';
import 'catalog_pins.dart';
import 'yandex_disk_service.dart';

enum LibrarySort {
  ascending('По названию: А–Я'),
  descending('По названию: Я–А'),
  newest('Сначала новые'),
  oldest('Сначала старые');

  const LibrarySort(this.label);
  final String label;
}

class MusicLibraryRepository extends ChangeNotifier {
  MusicLibraryRepository({Future<List<int>> Function()? fetch})
    : _fetch = fetch ?? _fetchCatalog;

  static const cacheKey = 'cachedLibrary';
  static const _datesKey = 'library_first_seen';
  static const _newKey = 'library_recent_additions';
  final Future<List<int>> Function() _fetch;
  Future<void>? _loaded;
  Future<void>? _refreshing;
  List<Map<String, dynamic>> _items = const [];
  final _firstSeen = <String, DateTime>{};
  final _introduced = <String, DateTime>{};
  bool _hasBaseline = false;
  bool _disposed = false;

  bool get refreshing => _refreshing != null;

  static Future<List<int>> _fetchCatalog() =>
      YandexDiskService.fetchFileFromFolder(
        'https://disk.yandex.ru/d/2VqiMia3NJhzlQ',
        'library.json',
      );

  Future<void> load() => _loaded ??= _read();

  Future<void> _read() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(cacheKey);
    _hasBaseline = cached != null || prefs.containsKey(_datesKey);
    if (cached != null) {
      try {
        _items = _parse(jsonDecode(cached));
      } on FormatException catch (error) {
        debugPrint('Could not read the library cache: $error');
        _hasBaseline = prefs.containsKey(_datesKey);
      }
    }
    _firstSeen.addAll(_readDates(prefs.getString(_datesKey)));
    for (final item in _items) {
      _firstSeen.putIfAbsent(
        CatalogPins.keyFor(item),
        () => _addedAt(item) ?? DateTime.fromMillisecondsSinceEpoch(0),
      );
    }
    _introduced.addAll(_readDates(prefs.getString(_newKey)));
    if (!_disposed) notifyListeners();
  }

  static List<Map<String, dynamic>> _parse(Object? data) {
    if (data is! List || data.any((item) => item is! Map<String, dynamic>)) {
      throw const FormatException('Некорректный каталог');
    }
    return data.cast<Map<String, dynamic>>().toList(growable: false);
  }

  static Map<String, DateTime> _readDates(String? json) {
    if (json == null) return {};
    try {
      final data = jsonDecode(json);
      if (data is Map<String, dynamic>) {
        return {
          for (final entry in data.entries)
            if (DateTime.tryParse(entry.value.toString()) case final date?)
              entry.key: date,
        };
      }
    } on FormatException catch (error) {
      debugPrint('Could not read library dates: $error');
    }
    return {};
  }

  Future<void> refresh() {
    return _refreshing ??= Future<void>.microtask(() async {
      if (!_disposed) notifyListeners();
      await load();
      final decoded = jsonDecode(utf8.decode(await _fetch()));
      final items = _parse(
        decoded is Map<String, dynamic> ? decoded['items'] : null,
      );
      final previous = _items.map(CatalogPins.keyFor).toSet();
      final now = DateTime.now();
      final dates = Map.of(_firstSeen);
      final introduced = Map.of(_introduced)..removeWhere(
        (_, date) => now.difference(date) >= const Duration(days: 7),
      );
      for (final item in items) {
        final key = CatalogPins.keyFor(item);
        if (_hasBaseline &&
            !previous.contains(key) &&
            !dates.containsKey(key)) {
          introduced[key] = now;
        }
        dates.putIfAbsent(key, () => _addedAt(item) ?? now);
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(cacheKey, jsonEncode(items));
      await prefs.setString(
        _datesKey,
        jsonEncode(
          dates.map((key, date) => MapEntry(key, date.toIso8601String())),
        ),
      );
      await prefs.setString(
        _newKey,
        jsonEncode(
          introduced.map((key, date) => MapEntry(key, date.toIso8601String())),
        ),
      );
      _items = items;
      _hasBaseline = true;
      _firstSeen.addAll(dates);
      _introduced
        ..clear()
        ..addAll(introduced);
    }).whenComplete(() {
      _refreshing = null;
      if (!_disposed) notifyListeners();
    });
  }

  Map<String, dynamic>? findById(Object id) {
    for (final item in _items) {
      if (item['id']?.toString() == id.toString()) return item;
    }
    return null;
  }

  Iterable<Map<String, dynamic>> get items => _items;

  List<Map<String, dynamic>> works({required bool notes}) =>
      _items.where((item) {
        return notes
            ? CatalogAvailability.pdfFileName(item) != null
            : tracksFor(item).isNotEmpty;
      }).toList();

  static Iterable<Map<String, dynamic>> tracksFor(Map<String, dynamic> item) {
    final audio = item['audio'];
    return audio is List
        ? audio.whereType<Map<String, dynamic>>().where(
          (track) =>
              track['url'] is String &&
              (track['url'] as String).trim().isNotEmpty,
        )
        : const [];
  }

  static String normalize(String text) => text
      .toLowerCase()
      .replaceAll('ё', 'е')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');

  static bool matches(Map<String, dynamic> item, String query) {
    final normalized = normalize(query);
    final byTag = normalized.startsWith('#');
    final words = (byTag ? normalized.substring(1).trim() : normalized).split(
      ' ',
    );
    final tags = item['tags'];
    final text =
        byTag
            ? normalize(tags is List ? tags.whereType<String>().join(' ') : '')
            : normalize(item['title']?.toString() ?? '');
    return words.every(text.contains);
  }

  static DateTime? _addedAt(Map<String, dynamic> item) => DateTime.tryParse(
    (item['addedAt'] ?? item['dateAdded'] ?? item['createdAt'])?.toString() ??
        '',
  );

  bool isNew(Map<String, dynamic> item) {
    final date = _introduced[CatalogPins.keyFor(item)];
    return date != null &&
        DateTime.now().difference(date) < const Duration(days: 7);
  }

  int compare(
    Map<String, dynamic> a,
    Map<String, dynamic> b,
    LibrarySort sort,
  ) {
    final title = normalize(
      a['title']?.toString() ?? '',
    ).compareTo(normalize(b['title']?.toString() ?? ''));
    final stable =
        title != 0
            ? title
            : CatalogPins.keyFor(a).compareTo(CatalogPins.keyFor(b));
    if (sort == LibrarySort.ascending) return stable;
    if (sort == LibrarySort.descending) return title == 0 ? stable : -title;
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    final aDate = _addedAt(a) ?? _firstSeen[CatalogPins.keyFor(a)] ?? epoch;
    final bDate = _addedAt(b) ?? _firstSeen[CatalogPins.keyFor(b)] ?? epoch;
    final byDate = aDate.compareTo(bDate);
    return byDate == 0
        ? stable
        : (sort == LibrarySort.newest ? -byDate : byDate);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
