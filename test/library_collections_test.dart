import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_application_1/screens/pdf_viewer_screen.dart';
import 'package:flutter_application_1/screens/sheet_music_screen.dart';
import 'package:flutter_application_1/services/catalog_pins.dart';
import 'package:flutter_application_1/services/library_collections.dart';
import 'package:flutter_application_1/services/library_downloads.dart';
import 'package:flutter_application_1/services/music_library_repository.dart';
import 'package:flutter_application_1/services/pdf_sequence.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final first = <String, dynamic>{'id': 'first', 'title': 'Первая'};
  final second = <String, dynamic>{'id': 'second', 'title': 'Вторая'};

  test(
    'Folders retain order and unavailable works across reload and catalog changes',
    () async {
      SharedPreferences.setMockInitialValues({});
      final store = LibraryCollections();
      addTearDown(store.dispose);
      await store.saveFolder('Концерт', 0xFF6750A4, 'concert');
      final id = store.folders.single.id;
      await store.addWorks(id, [first, second, first]);
      await store.reorder(id, 1, 0);
      await store.copyFolder(id);
      final copyId = store.folders.last.id;
      final library = MusicLibraryRepository(
        fetch:
            () async => utf8.encode(
              jsonEncode({
                'items': [first],
              }),
            ),
      );
      addTearDown(library.dispose);
      await library.refresh();

      final restored = LibraryCollections();
      addTearDown(restored.dispose);
      await restored.ready;
      final keys = [CatalogPins.keyFor(second), CatalogPins.keyFor(first)];
      expect(restored.folder(id)!.works, keys);
      expect(restored.folder(copyId)!.works, keys);
      expect(restored.titleFor(keys.first), 'Вторая');
      expect(library.findById('second'), isNull);
      await restored.deleteFolder(id);
      expect(restored.folder(copyId)!.works, keys);
      expect(library.findById('first'), first);
    },
  );

  test(
    'Personal tags with the same name as a catalog tag remain independent',
    () async {
      final work = {
        ...first,
        'tags': ['Концерт'],
      };
      SharedPreferences.setMockInitialValues({});
      final store = LibraryCollections();
      addTearDown(store.dispose);
      final library = MusicLibraryRepository(
        fetch:
            () async => utf8.encode(
              jsonEncode({
                'items': [work],
              }),
            ),
      );
      addTearDown(library.dispose);
      await store.saveTag('Концерт', 0xFF6750A4);
      final id = store.tags.single.id;
      final key = CatalogPins.keyFor(work);
      await store.setTag(id, key, true);
      await library.refresh();
      final restored = LibraryCollections();
      addTearDown(restored.dispose);
      await restored.ready;
      expect(restored.tag(id)?.works, {key});
      await restored.saveTag('Мой концерт', 0xFF166B65, id: id);
      expect(library.findById('first')?['tags'], ['Концерт']);
      await restored.deleteTag(id);
      expect(restored.tags, isEmpty);
      expect(library.findById('first')?['tags'], ['Концерт']);
    },
  );

  test('Sequence page numbers keep the order and boundaries of the folder', () {
    final sequence = PdfSequence(const [
      PdfScore('Вторая', '/second.pdf', [1.4, 1.4]),
      PdfScore('Первая', '/first.pdf', [1.2, 1.2, 1.4]),
    ]);
    expect(sequence.starts, [0, 2]);
    expect(sequence.pages.map((page) => page.score), [0, 0, 1, 1, 1]);
    expect(sequence.pages.map((page) => page.page), [0, 1, 0, 1, 2]);
  });

  testWidgets('The ordinary viewer can jump to the next work in a sequence', (
    tester,
  ) async {
    const channel = MethodChannel('accord/pdf_pages');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (_) => Future<Object?>.value(
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVQIHWP4z8DwHwAFgAI/ScL6aAAAAABJRU5ErkJggg==',
        ),
      ),
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PDFViewerScreen.sequence(
          title: 'Папка',
          sequence: PdfSequence(const [
            PdfScore('Первая', '/first.pdf', [1.4, 1.4]),
            PdfScore('Вторая', '/second.pdf', [1.2, 1.2]),
          ]),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('1 / 4'), findsOneWidget);
    await tester.tap(find.byTooltip('Следующее произведение'));
    await tester.pump();
    expect(find.text('Вторая'), findsOneWidget);
    expect(find.text('3 / 4'), findsOneWidget);
  });

  testWidgets('Opening a folder discloses missing and unavailable scores', (
    tester,
  ) async {
    final directory = await tester.runAsync(
      () => Directory.systemTemp.createTemp('accord-folder-test-'),
    );
    final provider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _FolderTestPath(directory!.path);
    addTearDown(() async {
      PathProviderPlatform.instance = provider;
      await directory.delete();
    });
    final score = {...first, 'pdfUrl': 'https://example.invalid/sheet'};
    SharedPreferences.setMockInitialValues({
      'cachedLibrary': jsonEncode([score, second]),
    });
    final collections = LibraryCollections();
    final library = MusicLibraryRepository();
    await collections.saveFolder('Пробная папка', 0xFF6750A4, 'concert');
    await collections.addWorks(collections.folders.single.id, [score, second]);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => collections),
          ChangeNotifierProvider(create: (_) => library),
          ChangeNotifierProvider(create: (_) => LibraryDownloads()),
        ],
        child: const MaterialApp(home: SheetMusicScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Мои папки'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Пробная папка'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Открыть все ноты'));
      for (var attempt = 0; attempt < 30; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump(const Duration(milliseconds: 50));
        if (find.text('Некоторые ноты ещё не скачаны').evaluate().isNotEmpty)
          break;
      }
    });
    expect(find.text('Некоторые ноты ещё не скачаны'), findsOneWidget);
    expect(find.textContaining('Нет PDF в каталоге: Вторая'), findsOneWidget);
    expect(find.text('Скачать недостающее'), findsOneWidget);
    expect(find.byType(PDFViewerScreen), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _FolderTestPath extends PathProviderPlatform {
  _FolderTestPath(this.path);
  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}
