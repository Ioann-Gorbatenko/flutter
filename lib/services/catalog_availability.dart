import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import 'audio_cache_service.dart';

class CatalogAvailability {
  const CatalogAvailability({this.pdf = const {}, this.audio = const {}});

  final Set<String> pdf;
  final Set<String> audio;

  static String? pdfFileName(Map<String, dynamic> item) {
    final url = item['pdfUrl'];
    if (url is! String || url.trim().isEmpty) return null;
    return '${sha256.convert(utf8.encode(url.trim()))}.pdf';
  }

  static Future<CatalogAvailability> read() async {
    final directory = await getApplicationDocumentsDirectory();
    final files = await Future.wait([
      _fileNames(Directory('${directory.path}/pdf'), '.pdf'),
      _fileNames(Directory('${directory.path}/audio'), '.mp3'),
    ]);
    return CatalogAvailability(pdf: files[0], audio: files[1]);
  }

  static Future<Set<String>> _fileNames(
    Directory directory,
    String suffix,
  ) async {
    final names = <String>{};
    if (!await directory.exists()) return names;

    await for (final entry in directory.list(followLinks: false)) {
      if (entry is! File || !entry.path.toLowerCase().endsWith(suffix))
        continue;
      try {
        if (await entry.length() > 0) names.add(entry.uri.pathSegments.last);
      } on FileSystemException {
        // A download can be deleted or renamed during the scan.
      }
    }
    return names;
  }

  bool hasNotes(Map<String, dynamic> item) => pdf.contains(pdfFileName(item));

  bool hasTrack(Map<String, dynamic> item, Map<String, dynamic> track) {
    final url = track['url'];
    if (url is! String || url.trim().isEmpty) return false;
    return audio.contains(AudioCacheService.fileName(url)) ||
        AudioCacheService.legacyNames(
          item['id'],
          item['title'],
          track['id'],
        ).any(audio.contains);
  }

  String? musicStatus(Map<String, dynamic> item) {
    final tracks = item['audio'];
    if (tracks is! List) return null;
    final available = tracks.whereType<Map<String, dynamic>>().where(
      (track) =>
          track['url'] is String && (track['url'] as String).trim().isNotEmpty,
    );
    final count = available.where((track) => hasTrack(item, track)).length;
    if (count == 0) return null;
    return count == available.length
        ? 'Все записи доступны офлайн'
        : 'Офлайн доступно записей: $count из ${available.length}';
  }
}
