import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import 'yandex_disk_service.dart';

class AudioCacheService {
  static final _pending = <String, Future<File>>{};

  static String fileName(String url) =>
      '${sha256.convert(utf8.encode(url.trim()))}.mp3';

  static List<String> legacyNames(
    Object? itemId,
    Object? itemTitle,
    Object? trackId,
  ) {
    final track = trackId?.toString();
    if (track == null || track.isEmpty || track == 'unknown_audio') return [];
    return {
      if (itemId != null && itemId.toString().isNotEmpty)
        '${itemId}_$track.mp3',
      if (itemTitle != null && itemTitle.toString().isNotEmpty)
        '${itemTitle}_$track.mp3',
    }.map(_safeName).toList();
  }

  static String _safeName(String name) =>
      name.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');

  static Future<File> getAudioFile(
    String publicUrl, {
    List<String> legacy = const [],
  }) {
    final url = publicUrl.trim();
    if (url.isEmpty) return Future.error(ArgumentError('У записи нет ссылки'));
    final name = fileName(url);
    return _pending.putIfAbsent(
      name,
      () => _load(url, name, legacy).whenComplete(() {
        _pending.remove(name);
      }),
    );
  }

  static Future<File> _load(
    String url,
    String name,
    List<String> legacy,
  ) async {
    final dir = await getApplicationDocumentsDirectory();
    final audioDir = await Directory(
      '${dir.path}/audio',
    ).create(recursive: true);
    final target = File('${audioDir.path}/$name');
    if (await target.exists() && await target.length() > 0) return target;

    for (final previous in legacy) {
      final source = File('${audioDir.path}/${_safeName(previous)}');
      if (await source.exists() && await source.length() > 0) {
        try {
          return await source.rename(target.path);
        } on FileSystemException {
          if (await source.exists()) return source;
        }
      }
    }

    final bytes = await YandexDiskService.downloadFileBytes(url);
    if (bytes.isEmpty) throw const FormatException('Запись пуста');
    final workDir = await audioDir.createTemp('.download-');
    final temporary = File('${workDir.path}/$name');
    try {
      await temporary.writeAsBytes(bytes);
      return await temporary.rename(target.path);
    } finally {
      if (await temporary.exists()) await temporary.delete();
      await workDir.delete();
    }
  }
}
