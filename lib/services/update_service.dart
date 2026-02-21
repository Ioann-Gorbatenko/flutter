import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter_application_1/services/yandex_disk_service.dart';
import 'package:url_launcher/url_launcher.dart';

class UpdateService {
  static const String folderPublicUrl =
      "https://disk.yandex.ru/d/HPjUTB-8ckKQig";

  static Future<void> checkForUpdate(BuildContext context) async {
    try {
      final jsonBytes = await YandexDiskService.fetchFileFromFolder(
        folderPublicUrl,
        "update.json",
      );

      final jsonData = jsonDecode(utf8.decode(jsonBytes));

      final serverBuild = jsonData["build"];
      final serverVersion = jsonData["version"];
      final force = jsonData["force"] ?? false;
      final changelog = List<String>.from(jsonData["changelog"] ?? []);
      final downloadUrl = jsonData["url"]; // ссылка на Яндекс.Диск

      final packageInfo = await PackageInfo.fromPlatform();
      final currentBuild = int.parse(packageInfo.buildNumber);
      if (serverBuild > currentBuild) {
        _showUpdateDialog(
          context,
          serverVersion,
          changelog,
          force,
          downloadUrl,
        );
      }
    } catch (e) {
      print("Ошибка проверки обновления: $e");
    }
  }

  static void _showUpdateDialog(
    BuildContext context,
    String version,
    List<String> changelog,
    bool force,
    String downloadUrl,
  ) {
    showDialog(
      context: context,
      barrierDismissible: !force,
      builder: (context) {
        return AlertDialog(
          backgroundColor: Theme.of(context).colorScheme.surface,
          title: Text(
            force ? "Требуется обновление" : "Доступна новая версия $version",
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (changelog.isNotEmpty) ...[
                Text(
                  "Что нового:",
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                ...changelog.map(
                  (e) => Text(
                    "• $e",
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            if (!force)
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  "Позже",
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(context);
                await _openYandexDisk(downloadUrl);
              },
              child: const Text("Обновить"),
            ),
          ],
        );
      },
    );
  }

  static Future<void> _openYandexDisk(String url) async {
    final uri = Uri.parse(url);

    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}
