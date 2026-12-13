import 'dart:async';
import 'dart:convert';

import 'package:flutter_application_1/services/catalog_availability.dart';
import 'package:flutter_application_1/services/library_downloads.dart';
import 'package:flutter_application_1/services/music_library_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Map<String, dynamic> item(String id, String title, {String? url}) => {
    'id': id,
    'title': title,
    if (url != null) 'pdfUrl': url,
  };

  test(
    'Shares a refresh and identifies new entries after the initial catalog',
    () async {
      SharedPreferences.setMockInitialValues({});
      final first = item(
        'one',
        'Ёлка зелёная',
        url: 'https://example.invalid/one',
      );
      final second = item('two', 'Хор', url: 'https://example.invalid/two');
      var requests = 0;
      final initial = Completer<List<int>>();
      final library = MusicLibraryRepository(
        fetch: () {
          requests++;
          return requests == 1
              ? initial.future
              : Future.value(
                utf8.encode(
                  jsonEncode({
                    'items': [first, second],
                  }),
                ),
              );
        },
      );
      addTearDown(library.dispose);
      final refresh = library.refresh();
      expect(library.refresh(), same(refresh));
      initial.complete(
        utf8.encode(
          jsonEncode({
            'items': [first],
          }),
        ),
      );
      await refresh;
      expect(requests, 1);
      expect(library.isNew(first), isFalse);
      expect(MusicLibraryRepository.matches(first, ' зеленая   елка '), isTrue);
      await library.refresh();
      expect(library.findById('two'), second);
      expect(library.isNew(second), isTrue);
      expect(library.compare(second, first, LibrarySort.newest), lessThan(0));
    },
  );

  test(
    'Counts missing files once even when several works use the same URL',
    () {
      final first = item(
        'one',
        'Первая',
        url: 'https://example.invalid/shared',
      );
      final duplicate = item(
        'two',
        'Вторая',
        url: ' https://example.invalid/shared ',
      );
      final other = item(
        'three',
        'Третья',
        url: 'https://example.invalid/other',
      );
      final plan = LibraryDownloadPlan.build(
        [first, duplicate, other],
        CatalogAvailability(pdf: {CatalogAvailability.pdfFileName(first)!}),
        notes: true,
      );
      expect(plan.works, 3);
      expect(plan.total, 2);
      expect(plan.available, 1);
      expect(plan.missing.single.title, 'Третья');
    },
  );

  test('Waits for Wi-Fi and continues after an individual failure', () async {
    final network = StreamController<bool>.broadcast();
    addTearDown(network.close);
    var wifi = false;
    final started = <String>[];
    final downloads = LibraryDownloads(
      hasWifi: () async => wifi,
      wifiChanges: network.stream,
      save: (file) async {
        started.add(file.title);
        if (file.title == 'Ошибка') throw StateError('download failed');
        return 12;
      },
    );
    addTearDown(downloads.dispose);
    final run = downloads.start(
      [
        LibraryFile(item('one', 'Ошибка'), 'https://example.invalid/one'),
        LibraryFile(item('two', 'Запись'), 'https://example.invalid/two'),
      ],
      notes: false,
      wifiOnly: true,
    );
    await Future<void>.delayed(Duration.zero);
    expect(downloads.paused, isTrue);
    expect(started, isEmpty);
    wifi = true;
    network.add(true);
    await run;
    expect(downloads.saved, 1);
    expect(downloads.failed.single.title, 'Ошибка');
    expect(downloads.bytes, 12);
  });

  test(
    'Cancel keeps the current successful file and skips the next one',
    () async {
      final finished = Completer<int>();
      final started = <String>[];
      final downloads = LibraryDownloads(
        hasWifi: () async => true,
        wifiChanges: const Stream.empty(),
        save: (file) {
          started.add(file.title);
          return finished.future;
        },
      );
      addTearDown(downloads.dispose);
      final run = downloads.start(
        [
          LibraryFile(item('one', 'Первый'), 'https://example.invalid/one'),
          LibraryFile(item('two', 'Второй'), 'https://example.invalid/two'),
        ],
        notes: true,
        wifiOnly: false,
      );
      downloads.cancel();
      finished.complete(20);
      await run;
      expect(started, ['Первый']);
      expect(downloads.saved, 1);
      expect(downloads.cancelled, isTrue);
    },
  );
}
