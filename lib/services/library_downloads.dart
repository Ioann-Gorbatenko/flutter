import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'audio_cache_service.dart';
import 'catalog_availability.dart';
import 'music_library_repository.dart';
import 'pdf_cache_service.dart';
import 'yandex_disk_service.dart';

class LibraryFile {
  LibraryFile(this.item, this.url, {this.track, this.legacy = const []});

  final Map<String, dynamic> item;
  final String url;
  final Map<String, dynamic>? track;
  final List<String> legacy;
  String get title =>
      (item['title'] ?? item['id'] ?? 'Без названия').toString();

  Future<File> download() =>
      track == null
          ? PdfCacheService.getFile(item)
          : AudioCacheService.getAudioFile(url, legacy: legacy);
}

class LibraryDownloadPlan {
  const LibraryDownloadPlan(this.works, this.total, this.missing);

  final int works;
  final int total;
  final List<LibraryFile> missing;
  int get available => total - missing.length;

  factory LibraryDownloadPlan.all(
    List<Map<String, dynamic>> works,
    CatalogAvailability offline,
  ) {
    final notes = LibraryDownloadPlan.build(works, offline, notes: true);
    final music = LibraryDownloadPlan.build(works, offline, notes: false);
    return LibraryDownloadPlan(works.length, notes.total + music.total, [
      ...notes.missing,
      ...music.missing,
    ]);
  }

  factory LibraryDownloadPlan.build(
    List<Map<String, dynamic>> works,
    CatalogAvailability offline, {
    required bool notes,
  }) {
    final files = <String, LibraryFile>{};
    final available = <String>{};
    for (final item in works) {
      if (notes) {
        if (CatalogAvailability.pdfFileName(item) == null) continue;
        final url = (item['pdfUrl'] as String).trim();
        files.putIfAbsent(url, () => LibraryFile(item, url));
        if (offline.hasNotes(item)) available.add(url);
      } else {
        for (final track in MusicLibraryRepository.tracksFor(item)) {
          final url = (track['url'] as String).trim();
          final prior = files[url];
          final legacy = {
            ...?prior?.legacy,
            ...AudioCacheService.legacyNames(
              item['id'],
              item['title'],
              track['id'],
            ),
          };
          files[url] = LibraryFile(
            prior?.item ?? item,
            url,
            track: prior?.track ?? track,
            legacy: legacy.toList(),
          );
          if (offline.hasTrack(item, track)) available.add(url);
        }
      }
    }
    return LibraryDownloadPlan(
      works.length,
      files.length,
      files.values.where((file) => !available.contains(file.url)).toList(),
    );
  }
}

class LibraryDownloads extends ChangeNotifier {
  LibraryDownloads({
    Future<bool> Function()? hasWifi,
    Stream<bool>? wifiChanges,
    Future<int> Function(LibraryFile)? save,
  }) : _hasWifi =
           hasWifi ??
           (() async => (await Connectivity().checkConnectivity()).contains(
             ConnectivityResult.wifi,
           )),
       _wifiChanges =
           wifiChanges ??
           Connectivity().onConnectivityChanged.map(
             (results) => results.contains(ConnectivityResult.wifi),
           ),
       _save = save ?? ((file) async => (await file.download()).length());

  static const wifiKey = 'library_download_wifi_only';
  final Future<bool> Function() _hasWifi;
  final Stream<bool> _wifiChanges;
  final Future<int> Function(LibraryFile) _save;
  bool running = false;
  bool paused = false;
  bool cancelled = false;
  bool notes = false;
  bool wifiOnly = true;
  String? scope;
  int total = 0;
  int saved = 0;
  int bytes = 0;
  String? current;
  Object? error;
  final failed = <LibraryFile>[];
  final _sizes = <String, int>{};
  Completer<void>? _cancel;
  bool _disposed = false;

  Future<bool> hasWifi() => _hasWifi();

  Future<int?> estimateSize(LibraryFile file) async {
    if (_sizes.containsKey(file.url)) return _sizes[file.url];
    final prefs = await SharedPreferences.getInstance();
    final key = 'library_metadata_size:${AudioCacheService.fileName(file.url)}';
    final stored = prefs.getInt(key);
    if (stored != null) return _sizes[file.url] = stored;
    final metadata = await YandexDiskService.publicFileSize(file.url);
    if (metadata != null) {
      _sizes[file.url] = metadata;
      await prefs.setInt(key, metadata);
    }
    return metadata;
  }

  Future<void> start(
    List<LibraryFile> files, {
    required bool notes,
    required bool wifiOnly,
    String? scope,
  }) async {
    if (running || files.isEmpty || _disposed) return;
    this.notes = notes;
    this.wifiOnly = wifiOnly;
    this.scope = scope;
    total = files.length;
    saved = 0;
    bytes = 0;
    failed.clear();
    cancelled = false;
    error = null;
    running = true;
    final cancellation = _cancel = Completer<void>();
    notifyListeners();
    try {
      for (final file in files) {
        if (cancelled) break;
        while (wifiOnly && !cancelled && !await _hasWifi()) {
          await _waitForWifi(cancellation.future);
        }
        if (cancelled) break;
        current = file.title;
        notifyListeners();
        try {
          bytes += await _save(file);
          saved++;
        } catch (failure) {
          failed.add(file);
          error ??= failure;
        }
        if (!_disposed) notifyListeners();
      }
    } catch (failure) {
      error = failure;
    } finally {
      running = false;
      current = null;
      paused = false;
      _cancel = null;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _waitForWifi(Future<void> cancellation) async {
    if (cancelled) return;
    paused = true;
    notifyListeners();
    final ready = Completer<void>();
    final subscription = _wifiChanges.listen(
      (connected) {
        if (connected && !ready.isCompleted) ready.complete();
      },
      onError: (Object error, StackTrace stack) {
        if (!ready.isCompleted) ready.completeError(error, stack);
      },
    );
    try {
      // Recheck after listening so a reconnection cannot slip between checks.
      final waiting = Future.any([ready.future, cancellation]);
      if (await _hasWifi() && !ready.isCompleted) ready.complete();
      await waiting;
    } finally {
      await subscription.cancel();
      paused = false;
    }
  }

  void cancel() {
    if (!running || cancelled) return;
    cancelled = true;
    _cancel?.complete();
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    cancel();
    super.dispose();
  }
}
