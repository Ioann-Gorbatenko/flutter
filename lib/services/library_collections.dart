import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catalog_pins.dart';

class MusicFolder {
  const MusicFolder(this.id, this.name, this.color, this.icon, this.works);
  final String id;
  final String name;
  final int color;
  final String icon;
  final List<String> works;

  MusicFolder copyWith({
    String? id,
    String? name,
    int? color,
    String? icon,
    List<String>? works,
  }) => MusicFolder(
    id ?? this.id,
    name ?? this.name,
    color ?? this.color,
    icon ?? this.icon,
    List.unmodifiable(works ?? this.works),
  );

  factory MusicFolder.fromJson(Map<String, dynamic> json) => MusicFolder(
    json['id'] as String,
    json['name'] as String,
    json['color'] as int,
    json['icon'] as String,
    List.unmodifiable(List<String>.from(json['works'] as List)),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'color': color,
    'icon': icon,
    'works': works,
  };
}

class UserTag {
  const UserTag(this.id, this.name, this.color, this.works);
  final String id;
  final String name;
  final int color;
  final Set<String> works;

  UserTag copyWith({String? name, int? color, Set<String>? works}) => UserTag(
    id,
    name ?? this.name,
    color ?? this.color,
    Set.unmodifiable(works ?? this.works),
  );

  factory UserTag.fromJson(Map<String, dynamic> json) => UserTag(
    json['id'] as String,
    json['name'] as String,
    json['color'] as int,
    Set.unmodifiable(List<String>.from(json['works'] as List)),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'color': color,
    'works': works.toList(),
  };
}

class LibraryCollections extends ChangeNotifier {
  static const _key = 'accord_library_collections';
  late final Future<void> ready = _load();
  Future<void> _tail = Future.value();
  Map<String, MusicFolder> _folders = {};
  Map<String, UserTag> _tags = {};
  Map<String, String> _titles = {};
  int _next = 0;
  bool _disposed = false;

  Iterable<MusicFolder> get folders => _folders.values;
  Iterable<UserTag> get tags => _tags.values;
  MusicFolder? folder(String id) => _folders[id];
  UserTag? tag(String id) => _tags[id];
  String titleFor(String key) => _titles[key] ?? 'Недоступное произведение';

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_key);
    if (saved == null) return;
    final json = jsonDecode(saved) as Map<String, dynamic>;
    _folders = {
      for (final entry
          in (json['folders'] as List).cast<Map<String, dynamic>>())
        entry['id'] as String: MusicFolder.fromJson(entry),
    };
    _tags = {
      for (final entry in (json['tags'] as List).cast<Map<String, dynamic>>())
        entry['id'] as String: UserTag.fromJson(entry),
    };
    _titles = Map<String, String>.from(json['titles'] as Map);
    _next = json['next'] as int;
    if (!_disposed) notifyListeners();
  }

  Future<void> _change(
    void Function(
      Map<String, MusicFolder> folders,
      Map<String, UserTag> tags,
      Map<String, String> titles,
    )
    change,
  ) {
    final job = _tail.then((_) async {
      await ready;
      final folders = Map.of(_folders);
      final tags = Map.of(_tags);
      final titles = Map.of(_titles);
      change(folders, tags, titles);
      final prefs = await SharedPreferences.getInstance();
      final saved = await prefs.setString(
        _key,
        jsonEncode({
          'folders': folders.values.map((folder) => folder.toJson()).toList(),
          'tags': tags.values.map((tag) => tag.toJson()).toList(),
          'titles': titles,
          'next': _next,
        }),
      );
      if (!saved) throw StateError('Не удалось сохранить подборки');
      _folders = folders;
      _tags = tags;
      _titles = titles;
      if (!_disposed) notifyListeners();
    });
    _tail = job.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {
        debugPrint('Could not save library collections: $error');
      },
    );
    return job;
  }

  Future<void> saveFolder(String name, int color, String icon, {String? id}) =>
      _change((folders, _, _) {
        final key = id ?? 'folder-${_next++}';
        folders[key] = (folders[key] ??
                MusicFolder(key, name, color, icon, const []))
            .copyWith(name: name.trim(), color: color, icon: icon);
      });

  Future<void> copyFolder(String id) => _change((folders, _, _) {
    final folder = folders[id]!;
    final key = 'folder-${_next++}';
    folders[key] = folder.copyWith(id: key, name: '${folder.name} — копия');
  });

  Future<void> deleteFolder(String id) =>
      _change((folders, _, _) => folders.remove(id));

  Future<void> addWorks(String id, Iterable<Map<String, dynamic>> items) =>
      _change((folders, _, titles) {
        final folder = folders[id]!;
        final keys = {...folder.works};
        for (final item in items) {
          final key = CatalogPins.keyFor(item);
          keys.add(key);
          titles[key] = item['title']?.toString() ?? 'Без названия';
        }
        folders[id] = folder.copyWith(works: keys.toList());
      });

  Future<void> removeWork(String id, String key) => _change((folders, _, _) {
    final folder = folders[id]!;
    folders[id] = folder.copyWith(
      works: folder.works.where((value) => value != key).toList(),
    );
  });

  Future<void> reorder(String id, int from, int to) => _change((folders, _, _) {
    final folder = folders[id]!;
    final works = folder.works.toList();
    if (to > from) to--;
    works.insert(to, works.removeAt(from));
    folders[id] = folder.copyWith(works: works);
  });

  Future<void> saveTag(String name, int color, {String? id}) =>
      _change((_, tags, _) {
        final key = id ?? 'tag-${_next++}';
        tags[key] = (tags[key] ?? UserTag(key, name, color, const {})).copyWith(
          name: name.trim(),
          color: color,
        );
      });

  Future<void> deleteTag(String id) => _change((_, tags, _) => tags.remove(id));

  Future<void> setTag(String id, String work, bool selected) =>
      _change((_, tags, _) {
        final tag = tags[id];
        if (tag == null) return;
        final works = {...tag.works};
        if (selected) {
          works.add(work);
        } else {
          works.remove(work);
        }
        tags[id] = tag.copyWith(works: works);
      });

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
