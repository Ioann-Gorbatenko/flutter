import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'pdf_viewer_screen.dart';

class ChoirBasicsScreen extends StatefulWidget {
  const ChoirBasicsScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(
    context,
  ).push<void>(MaterialPageRoute(builder: (_) => const ChoirBasicsScreen()));

  @override
  State<ChoirBasicsScreen> createState() => _ChoirBasicsScreenState();
}

class _ChoirBasicsScreenState extends State<ChoirBasicsScreen> {
  bool _opening = false;

  Future<void> _openBook() async {
    if (_opening) return;
    setState(() => _opening = true);
    Directory? temporaryDirectory;
    File? file;
    try {
      final bytes = await rootBundle.load('assets/learning/choir_basics.pdf');
      if (!mounted) return;
      final cache = await getTemporaryDirectory();
      temporaryDirectory = await cache.createTemp('accord-choir-basics-');
      file = File('${temporaryDirectory.path}/choir_basics.pdf');
      await file.writeAsBytes(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );
      if (!mounted) return;
      final path = file.path;
      final route = MaterialPageRoute<void>(
        builder:
            (_) => PDFViewerScreen(
              pdfPath: path,
              title: 'Основы нотной грамоты',
              audioTracks: const [],
            ),
      );
      await Navigator.of(context).push(route);
      await route.completed;
    } catch (error) {
      debugPrint('Could not open choir guide: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Не удалось открыть пособие. Попробуйте ещё раз.'),
          ),
        );
      }
    } finally {
      try {
        if (file != null && await file.exists()) await file.delete();
        if (temporaryDirectory != null) await temporaryDirectory.delete();
      } on FileSystemException catch (error) {
        debugPrint('Could not remove temporary guide: $error');
      }
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Хор с нуля')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Перед первой репетицией',
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                'Как найти свою партию в нотах и петь вместе с хором.',
              ),
              const SizedBox(height: 20),
              ListTile(
                leading: const Icon(Icons.image_outlined),
                title: const Text('Плакат «Хор с нуля»'),
                subtitle: const Text('Нотные знаки и примеры с приближением'),
                trailing: const Icon(Icons.chevron_right),
                onTap:
                    () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => const _RehearsalPoster(),
                      ),
                    ),
              ),
              ListTile(
                leading: const Icon(Icons.fact_check_outlined),
                title: const Text('Шпаргалка на репетицию'),
                subtitle: const Text(
                  'Партии, длительности, знаки и жесты дирижёра',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap:
                    () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => const _RehearsalCheatSheet(),
                      ),
                    ),
              ),
              ListTile(
                leading: const Icon(Icons.picture_as_pdf_outlined),
                title: const Text('Основы нотной грамоты'),
                subtitle: Text(
                  _opening ? 'Открываем пособие…' : 'Полное пособие · PDF',
                ),
                trailing:
                    _opening
                        ? const SizedBox.square(
                          dimension: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                        : const Icon(Icons.chevron_right),
                onTap: _opening ? null : _openBook,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RehearsalPoster extends StatelessWidget {
  const _RehearsalPoster();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Плакат «Хор с нуля»')),
    body: SafeArea(
      child: InteractiveViewer(
        maxScale: 6,
        child: SizedBox.expand(
          child: Image.asset(
            'assets/learning/rehearsal_poster.jpg',
            fit: BoxFit.contain,
            semanticLabel: 'Плакат по нотной грамоте для участников хора',
            errorBuilder:
                (_, _, _) =>
                    const Center(child: Text('Не удалось открыть плакат')),
          ),
        ),
      ),
    ),
  );
}

class _RehearsalCheatSheet extends StatelessWidget {
  const _RehearsalCheatSheet();

  static const _topics = [
    (
      'Как найти свою партию',
      [
        'Попроси дирижёра показать твою строку. S — сопрано, A — альт, T — тенор, B — бас.',
        'Читай слева направо. В следующей группе строк снова найди свою партию.',
        'Первый звук даст дирижёр. Если следующая нота расположена выше, пой выше. Если ниже — пой ниже.',
        'На нотном стане пять линий. Их считают снизу вверх. В скрипичном и басовом ключах одна и та же линия обозначает разные ноты.',
      ],
    ),
    (
      'Сколько длится звук',
      [
        'В размере 4/4 считай «раз-два-три-четыре». Между тактовыми чертами — один такт.',
        'Целая — 4 счёта, половинная — 2, четверть — 1, восьмая — ½, шестнадцатая — ¼ счёта.',
        'Во время паузы продолжай считать. Две восьмые укладываются в один счёт: «раз-и».',
      ],
    ),
    (
      'Знаки, которые меняют пение',
      [
        'Точка справа прибавляет половину длительности. Четверть с точкой длится полтора счёта.',
        'Дуга между одинаковыми нотами соединяет их в один звук. Не начинай вторую ноту заново.',
        'Фермата означает задержку звука или паузы. Продолжай по жесту дирижёра.',
        'У знака повтора вернись к началу отмеченного участка. Если начального знака нет, вернись к началу пьесы.',
      ],
    ),
    (
      'Высота и громкость',
      [
        '♯ Диез повышает ноту на полутон. ♭ Бемоль понижает на полутон. ♮ Бекар отменяет диез или бемоль.',
        'Знаки у ключа действуют на ноты с этим названием во всех октавах. Случайный знак действует на ту же ноту в этой октаве до конца такта.',
        'От тише к громче: pp, p, mp, mf, f, ff. Знаки крещендо и диминуэндо показывают, где постепенно прибавить или убавить громкость.',
      ],
    ),
    (
      'На репетиции',
      [
        'Держи ноты так, чтобы видеть руки дирижёра. Начинай и заканчивай звук по жесту.',
        'Если на один слог приходится несколько нот, тяни гласную и меняй высоту. Согласную произноси один раз.',
        'Вдыхай в отмеченных местах. При цепном дыхании вдыхай по очереди с соседями и возвращайся мягко.',
        'Если сбился, найди текущий такт и слова. Вступай, когда уверен в ноте и месте.',
        'Легато — связно. Стаккато — коротко. Маркато — подчёркнуто.',
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Шпаргалка на репетицию')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final (title, points) in _topics)
                Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(title, style: theme.textTheme.titleLarge),
                        ),
                        const SizedBox(height: 8),
                        for (final point in points)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              point,
                              style: theme.textTheme.bodyLarge,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
