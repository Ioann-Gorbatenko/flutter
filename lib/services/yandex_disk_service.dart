// lib/services/yandex_disk_service.dart
import 'dart:convert';
import 'package:http/http.dart' as http;

class YandexDiskService {
  /// Скачивает файл (возвращает байты) по полной публичной ссылке:
  /// https://disk.yandex.ru/d/... или https://disk.yandex.ru/i/...
  static Future<List<int>> downloadFileBytes(String publicUrl) async {
    final cleanUrl = publicUrl.trim();
    final apiUrl = Uri.parse(
      'https://cloud-api.yandex.net/v1/disk/public/resources/download',
    ).replace(queryParameters: {'public_key': cleanUrl});

    final metaResponse = await http.get(apiUrl);
    if (metaResponse.statusCode != 200) {
      throw Exception(
        'Не удалось получить ссылку на скачивание (статус ${metaResponse.statusCode})',
      );
    }

    final data = jsonDecode(metaResponse.body);
    final downloadUrl = data['href'] as String?;
    if (downloadUrl == null) {
      throw Exception('API не вернул прямую ссылку на файл');
    }

    final fileResponse = await http.get(Uri.parse(downloadUrl));
    if (fileResponse.statusCode != 200) {
      throw Exception(
        'Ошибка загрузки файла (статус ${fileResponse.statusCode})',
      );
    }

    return fileResponse.bodyBytes;
  }

  static Future<List<int>> fetchFileFromFolder(
    String folderPublicUrl,
    String fileName,
  ) async {
    final cleanFolderUrl = folderPublicUrl.trim();

    // Шаг 1: Получить содержимое папки
    final listUrl = Uri.parse(
      'https://cloud-api.yandex.net/v1/disk/public/resources',
    ).replace(queryParameters: {'public_key': cleanFolderUrl});

    final listResponse = await http.get(listUrl);
    if (listResponse.statusCode != 200) {
      throw Exception(
        'Не удалось получить содержимое папки (статус ${listResponse.statusCode})',
      );
    }

    final folderData = jsonDecode(listResponse.body);
    final items = folderData['_embedded']['items'] as List?;

    if (items == null) {
      throw Exception('Папка не содержит файлов');
    }

    // Шаг 2: Найти файл по имени
    final targetFile = items.firstWhere(
      (item) => (item['name'] as String?) == fileName,
      orElse: () => throw Exception('Файл "$fileName" не найден в папке'),
    );

    // Шаг 3: Получить public_key файла
    final filePublicKey = targetFile['public_url'] as String?;
    if (filePublicKey == null) {
      // fallback: иногда используется path
      final path = targetFile['path'] as String?;
      if (path == null) throw Exception('Не удалось определить ключ файла');
      // Для публичного API path не всегда работает, но попробуем
      final fileId = path.split('/').last;
      // Это рискованно — лучше использовать public_key
      throw Exception(
        'Файл не имеет public_key — убедитесь, что он доступен по публичной ссылке',
      );
    }

    // Шаг 4: Скачать файл по его public_key
    return downloadFileBytes(filePublicKey);
  }
}
