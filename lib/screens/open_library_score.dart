import 'dart:io';
import 'package:flutter/material.dart';
import '../services/pdf_cache_service.dart';
import '../services/music_library_repository.dart';
import '../services/user_error_message.dart';
import 'pdf_viewer_screen.dart';

Future<void> openLibraryScore(
  BuildContext context,
  Map<String, dynamic> note,
) async {
  final pdfUrl = (note['pdfUrl'] as String?)?.trim();
  if (pdfUrl == null || pdfUrl.isEmpty) return;

  final title = note['title'] as String? ?? note['id'].toString();

  final audioTracks = MusicLibraryRepository.tracksFor(note).toList();

  final navigator = Navigator.of(context);
  final loading = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder:
        (context) => PopScope(
          canPop: false,
          child: AlertDialog(
            scrollable: true,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor:
                          Theme.of(context).colorScheme.primaryContainer,
                      foregroundColor:
                          Theme.of(context).colorScheme.onPrimaryContainer,
                      child: const Icon(Icons.picture_as_pdf_outlined),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Открываем ноты',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(title, style: Theme.of(context).textTheme.bodyMedium),
                const SizedBox(height: 16),
                const LinearProgressIndicator(
                  borderRadius: BorderRadius.all(Radius.circular(4)),
                  semanticsLabel: 'Открываем партитуру',
                ),
              ],
            ),
          ),
        ),
  );
  navigator.push(loading);
  File? file;
  try {
    file = await PdfCacheService.getFile(note);
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(userErrorMessage(error, 'Не удалось открыть ноты')),
        ),
      );
    }
  } finally {
    if (loading.isActive) navigator.removeRoute(loading);
  }

  if (!context.mounted || file == null) return;
  final path = file.path;
  await navigator.push<void>(
    MaterialPageRoute(
      builder:
          (_) => PDFViewerScreen(
            pdfPath: path,
            title: title,
            audioTracks: audioTracks,
            itemId: note['id'],
            work: note,
            repair:
                () async =>
                    (await PdfCacheService.getFile(note, replace: true)).path,
          ),
    ),
  );
}
