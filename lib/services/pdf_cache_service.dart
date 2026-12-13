import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catalog_availability.dart';
import 'yandex_disk_service.dart';

class PdfCacheService {
  static final _pending = <String, Future<File>>{};
  static final _hashedName = RegExp(r'^[a-f0-9]{64}\.pdf$');

  static bool isLegacy(String name) => !_hashedName.hasMatch(name);
  static String titleKey(String name) => 'pdf_download_title:$name';

  static Future<File?> cachedFile(Map<String, dynamic> item) async {
    final name = CatalogAvailability.pdfFileName(item);
    if (name == null) return null;
    final documents = await getApplicationDocumentsDirectory();
    final file = File('${documents.path}/pdf/$name');
    return await file.exists() && await file.length() > 0 ? file : null;
  }

  static Future<File> getFile(
    Map<String, dynamic> item, {
    bool replace = false,
  }) async {
    final name = CatalogAvailability.pdfFileName(item);
    if (name == null) throw ArgumentError('У партитуры нет ссылки');
    final file = await _pending.putIfAbsent(
      name,
      () => _load(
        name,
        (item['pdfUrl'] as String).trim(),
        replace: replace,
      ).whenComplete(() {
        _pending.remove(name);
      }),
    );
    final title = item['title']?.toString().trim();
    if (title != null && title.isNotEmpty) {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(titleKey(name)) != title) {
        await prefs.setString(titleKey(name), title);
      }
    }
    return file;
  }

  static Future<File> _load(
    String name,
    String url, {
    required bool replace,
  }) async {
    final documents = await getApplicationDocumentsDirectory();
    final directory = await Directory(
      '${documents.path}/pdf',
    ).create(recursive: true);
    final target = File('${directory.path}/$name');
    if (!replace && await target.exists() && await target.length() > 0)
      return target;

    final bytes = await YandexDiskService.downloadFileBytes(url);
    if (bytes.length < 5 || String.fromCharCodes(bytes.take(5)) != '%PDF-') {
      throw const FormatException('Файл не является PDF');
    }

    final workDirectory = await directory.createTemp('.download-');
    final temporary = File('${workDirectory.path}/$name');
    try {
      await temporary.writeAsBytes(bytes);
      return await temporary.rename(target.path);
    } finally {
      if (await temporary.exists()) await temporary.delete();
      await workDirectory.delete();
    }
  }
}
