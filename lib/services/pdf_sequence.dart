import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class PdfDevice {
  static const _channel = MethodChannel('accord/pdf_pages');
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<List<double>> ratios(String path) async {
    final ratios = await _channel.invokeListMethod<double>('pages', {
      'path': path,
    });
    if (ratios == null ||
        ratios.isEmpty ||
        ratios.any((ratio) => !ratio.isFinite || ratio <= 0)) {
      throw const FormatException('Не удалось прочитать страницы PDF');
    }
    return ratios;
  }

  static Future<Uint8List> render(String path, int page) async =>
      (await _channel.invokeMethod<Uint8List>('render', {
        'path': path,
        'page': page,
      }))!;

  static Future<void> keepAwake(bool enabled) => _setWindow('awake', enabled);

  static Future<void> fullscreen(bool enabled) =>
      _setWindow('fullscreen', enabled);

  static Future<void> _setWindow(String method, bool enabled) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>(method, enabled);
    } catch (error) {
      debugPrint('Could not set PDF window state: $error');
    }
  }
}

class PdfScore {
  const PdfScore(this.title, this.path, this.ratios);
  final String title;
  final String path;
  final List<double> ratios;
}

class PdfSequence {
  PdfSequence(List<PdfScore> scores) : scores = List.unmodifiable(scores) {
    for (final (index, score) in scores.indexed) {
      starts.add(pages.length);
      for (final (page, ratio) in score.ratios.indexed) {
        pages.add((score: index, page: page, ratio: ratio));
      }
    }
  }

  final List<PdfScore> scores;
  final starts = <int>[];
  final pages = <({int score, int page, double ratio})>[];
}
