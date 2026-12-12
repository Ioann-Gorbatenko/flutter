import 'dart:io';

import 'package:flutter_application_1/services/audio_cache_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Migrates an existing track into the shared cache without downloading',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'accord-audio-test-',
      );
      final provider = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _TemporaryPathProvider(directory.path);
      final audio = await Directory('${directory.path}/audio').create();
      final previous = await File(
        '${audio.path}/song_track.mp3',
      ).writeAsBytes([1, 2, 3]);
      addTearDown(() async {
        PathProviderPlatform.instance = provider;
        final entries = await audio.list().toList();
        for (final entry in entries) {
          await entry.delete();
        }
        await audio.delete();
        await directory.delete();
      });

      const url = 'https://example.invalid/track';
      final pending = AudioCacheService.getAudioFile(
        url,
        legacy: AudioCacheService.legacyNames('song', 'Песня', 'track'),
      );
      expect(AudioCacheService.getAudioFile(url), same(pending));
      final migrated = await pending;
      final fromAnotherScreen = await AudioCacheService.getAudioFile(' $url ');
      expect(fromAnotherScreen.path, migrated.path);
      expect(await fromAnotherScreen.readAsBytes(), [1, 2, 3]);
      expect(await previous.exists(), isFalse);
    },
  );
}

class _TemporaryPathProvider extends PathProviderPlatform {
  _TemporaryPathProvider(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}
