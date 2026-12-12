import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CatalogPins {
  static const _preference = 'pinned_catalog_items';
  static final _keys = ValueNotifier<Set<String>>({});
  static ValueListenable<Set<String>> get keys => _keys;
  static bool _saving = false;

  static String keyFor(Map<String, dynamic> item) {
    final id = item['id']?.toString().trim();
    if (id != null && id.isNotEmpty) return 'id:$id';
    return 'title:${item['title']?.toString().trim().toLowerCase() ?? ''}';
  }

  static bool isPinned(Map<String, dynamic> item) =>
      _keys.value.contains(keyFor(item));

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = (prefs.getStringList(_preference) ?? []).toSet();
    if (!setEquals(saved, _keys.value)) _keys.value = saved;
  }

  static Future<void> toggle(Map<String, dynamic> item) async {
    if (_saving) return;
    _saving = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final updated = (prefs.getStringList(_preference) ?? []).toSet();
      final key = keyFor(item);
      if (!updated.remove(key)) updated.add(key);
      if (!await prefs.setStringList(_preference, updated.toList())) {
        throw StateError('Не удалось сохранить закрепление');
      }
      _keys.value = updated;
    } finally {
      _saving = false;
    }
  }

  static List<Map<String, dynamic>> pinnedFirst(
    List<Map<String, dynamic>> items,
  ) {
    final pinned = <Map<String, dynamic>>[];
    final other = <Map<String, dynamic>>[];
    for (final item in items) {
      (isPinned(item) ? pinned : other).add(item);
    }
    return [...pinned, ...other];
  }
}
