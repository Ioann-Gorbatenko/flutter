// lib/services/yandex_disk_service.dart
import 'dart:convert';
import 'package:http/http.dart' as http;

class YandexDiskService {
  static Future<int?> publicFileSize(String publicUrl) async {
    final metadata = Uri.https(
      'cloud-api.yandex.net',
      '/v1/disk/public/resources',
      {'public_key': publicUrl.trim(), 'fields': 'type,size'},
    );
    final response = await http
        .get(metadata)
        .timeout(const Duration(seconds: 5));
    if (response.statusCode != 200) return null;
    final data = jsonDecode(response.body);
    if (data is! Map<String, dynamic> || data['type'] != 'file') return null;
    final size = data['size'];
    return size is int && size >= 0 ? size : null;
  }

  /// Скачивает файл (возвращает байты) по полной публичной ссылке:
  /// https://disk.yandex.ru/d/... или https://disk.yandex.ru/i/...
  static Future<List<int>> downloadFileBytes(String publicUrl) async {
    final cleanUrl = publicUrl.trim();
    final apiUrl = Uri.parse(
      'https://cloud-api.yandex.net/v1/disk/public/resources/download',
    ).replace(queryParameters: {'public_key': cleanUrl});

    final metaResponse = await http
        .get(apiUrl)
        .timeout(const Duration(seconds: 15));
    if (metaResponse.statusCode != 200) {
      throw RemoteFileException(metaResponse.statusCode);
    }

    final data = jsonDecode(metaResponse.body);
    final downloadUrl = data['href'] as String?;
    if (downloadUrl == null) {
      throw Exception('API не вернул прямую ссылку на файл');
    }

    final fileResponse = await http
        .get(Uri.parse(downloadUrl))
        .timeout(const Duration(seconds: 90));
    if (fileResponse.statusCode != 200) {
      throw RemoteFileException(fileResponse.statusCode);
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

    final listResponse = await http
        .get(listUrl)
        .timeout(const Duration(seconds: 15));
    if (listResponse.statusCode != 200) {
      throw RemoteFileException(listResponse.statusCode);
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
      throw const RemoteFileException(404);
    }

    // Шаг 4: Скачать файл по его public_key
    return downloadFileBytes(filePublicKey);
  }
}

class RemoteFileException implements Exception {
  const RemoteFileException(this.statusCode);

  final int statusCode;

  @override
  String toString() => 'Remote file request failed (HTTP $statusCode)';
}
