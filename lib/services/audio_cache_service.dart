// lib/services/audio_cache_service.dart
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_application_1/services/yandex_disk_service.dart';

class AudioCacheService {
  static Future<File> getAudioFile(String publicUrl, String fileName) async {
    final dir = await getApplicationDocumentsDirectory();
    final audioDir = Directory('${dir.path}/audio');
    if (!await audioDir.exists()) {
      await audioDir.create(recursive: true);
    }

    // Очищаем имя файла
    final safeFileName = fileName.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
    final file = File('${audioDir.path}/$safeFileName');

    if (await file.exists()) {
      return file;
    }

    final bytes = await YandexDiskService.downloadFileBytes(publicUrl);
    await file.writeAsBytes(bytes);
    return file;
  }
}
