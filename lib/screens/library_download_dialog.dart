import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/catalog_availability.dart';
import '../services/library_downloads.dart';
import '../services/user_error_message.dart';

class LibraryDownloadDialog extends StatefulWidget {
  const LibraryDownloadDialog({
    super.key,
    required this.downloads,
    required this.works,
    required this.notes,
    this.includeAudio = false,
    this.scope,
    this.showPreviousResult = true,
  });

  final LibraryDownloads downloads;
  final List<Map<String, dynamic>> works;
  final bool notes;
  final bool includeAudio;
  final String? scope;
  final bool showPreviousResult;

  @override
  State<LibraryDownloadDialog> createState() => _LibraryDownloadDialogState();
}

class _LibraryDownloadDialogState extends State<LibraryDownloadDialog> {
  Future<LibraryDownloadPlan>? _plan;
  late bool _showRun;
  bool _wifiOnly = true;
  bool _starting = false;
  String? _error;
  int _known = 0;
  int _bytes = 0;
  bool _estimating = false;
  int _estimateVersion = 0;

  @override
  void initState() {
    super.initState();
    final downloads = widget.downloads;
    _showRun =
        downloads.running ||
        (widget.showPreviousResult &&
            downloads.total > 0 &&
            downloads.notes == widget.notes &&
            downloads.scope == widget.scope);
    if (_showRun) {
      _wifiOnly = downloads.wifiOnly;
    } else {
      _plan = _readPlan();
    }
  }

  Future<LibraryDownloadPlan> _readPlan() async {
    final prefs = await SharedPreferences.getInstance();
    final scan = await CatalogAvailability.read();
    final plan =
        widget.includeAudio
            ? LibraryDownloadPlan.all(widget.works, scan)
            : LibraryDownloadPlan.build(
              widget.works,
              scan,
              notes: widget.notes,
            );
    if (mounted) {
      setState(
        () => _wifiOnly = prefs.getBool(LibraryDownloads.wifiKey) ?? true,
      );
      if (!_showRun) _estimate(plan.missing);
    }
    return plan;
  }

  Future<void> _estimate(List<LibraryFile> files) async {
    if (files.isEmpty) return;
    final version = ++_estimateVersion;
    setState(() {
      _estimating = true;
      _bytes = 0;
      _known = 0;
    });
    final iterator = files.iterator;
    Future<void> worker() async {
      while (mounted &&
          !_showRun &&
          version == _estimateVersion &&
          iterator.moveNext()) {
        final file = iterator.current;
        try {
          final size = await widget.downloads.estimateSize(file);
          if (!mounted || version != _estimateVersion) return;
          if (size != null) {
            setState(() {
              _bytes += size;
              _known++;
            });
          }
        } catch (error) {
          debugPrint('Could not estimate a library download: $error');
        }
      }
    }

    await Future.wait([worker(), worker(), worker()]);
    if (mounted && version == _estimateVersion)
      setState(() => _estimating = false);
  }

  Future<void> _start(List<LibraryFile> files) async {
    if (_starting || widget.downloads.running) return;
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      if (_wifiOnly && !await widget.downloads.hasWifi()) {
        if (mounted)
          setState(
            () => _error = 'Подключитесь к Wi-Fi или отключите ограничение.',
          );
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(LibraryDownloads.wifiKey, _wifiOnly);
      if (!mounted) return;
      setState(() => _showRun = true);
      await widget.downloads.start(
        files,
        notes: widget.notes,
        wifiOnly: _wifiOnly,
        scope: widget.scope,
      );
    } catch (error) {
      if (mounted)
        setState(
          () => _error = userErrorMessage(error, 'Не удалось начать загрузку'),
        );
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  void _newPlan() {
    setState(() {
      _showRun = false;
      _error = null;
      _plan = _readPlan();
    });
  }

  String _size(int bytes) =>
      bytes >= 1024 * 1024
          ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} МБ'
          : '${(bytes / 1024).ceil()} КБ';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.downloads,
    builder:
        (context, _) =>
            _showRun || widget.downloads.running
                ? _progressDialog(context)
                : FutureBuilder<LibraryDownloadPlan>(
                  future: _plan,
                  builder:
                      (context, snapshot) => _confirmation(context, snapshot),
                ),
  );

  Widget _confirmation(
    BuildContext context,
    AsyncSnapshot<LibraryDownloadPlan> snapshot,
  ) {
    final plan = snapshot.data;
    final count = plan?.missing.length ?? 0;
    return AlertDialog(
      scrollable: true,
      title: Text(
        widget.includeAudio
            ? 'Скачать материалы?'
            : widget.notes
            ? 'Скачать все ноты?'
            : 'Скачать всю музыку?',
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (snapshot.hasError)
            const Text('Не удалось проверить сохранённые файлы.')
          else if (plan == null)
            const LinearProgressIndicator()
          else ...[
            Text('Произведений: ${plan.works}'),
            if (!widget.notes || widget.includeAudio)
              Text(
                '${widget.includeAudio ? 'Файлов' : 'Записей'}: ${plan.total}',
              ),
            Text('Уже скачано: ${plan.available}'),
            Text('Осталось скачать: $count'),
            if (count == 0)
              Text(
                plan.total == 0
                    ? 'В каталоге пока нет файлов.'
                    : 'Все материалы уже скачаны.',
              )
            else ...[
              const SizedBox(height: 8),
              Text(
                _known == count
                    ? 'Примерный размер: ${_size(_bytes)}'
                    : _known > 0
                    ? 'Известный объём: ${_size(_bytes)} ($_known из $count)'
                    : _estimating
                    ? 'Уточняем размер…'
                    : 'Размер неизвестен',
              ),
              CheckboxListTile(
                value: _wifiOnly,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Скачивать только через Wi-Fi'),
                onChanged:
                    _starting
                        ? null
                        : (value) => setState(() => _wifiOnly = value ?? true),
              ),
            ],
          ],
          if (_error != null) Text(_error!),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        if (snapshot.hasError)
          TextButton(onPressed: _newPlan, child: const Text('Повторить'))
        else if (count > 0 && plan != null)
          FilledButton(
            onPressed: _starting ? null : () => _start(plan.missing),
            child: const Text('Скачать'),
          ),
      ],
    );
  }

  Widget _progressDialog(BuildContext context) {
    final job = widget.downloads;
    final processed = job.saved + job.failed.length;
    final progress = job.total == 0 ? 0.0 : processed / job.total;
    final error = job.error;
    return AlertDialog(
      scrollable: true,
      title: Text('Скачивание материалов'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LinearProgressIndicator(value: progress),
          const SizedBox(height: 12),
          Text(
            'Скачано: ${job.saved} из ${job.total} · ${(progress * 100).round()}% обработано',
          ),
          if (job.bytes > 0) Text('Получено: ${_size(job.bytes)}'),
          if (job.failed.isNotEmpty) Text('Ошибок: ${job.failed.length}'),
          if (job.current != null && !job.paused) Text(job.current!),
          if (job.paused)
            const Text(
              'Ожидаем подключения к Wi-Fi. Загрузка продолжится автоматически.',
            ),
          if (job.cancelled)
            Text(
              job.running
                  ? 'Останавливаемся после текущего файла…'
                  : 'Загрузка отменена. Скачанные файлы сохранены.',
            )
          else if (!job.running && error != null)
            Text(userErrorMessage(error, 'Не удалось скачать все файлы'))
          else if (!job.running)
            const Text('Загрузка завершена'),
          if (_error != null) Text(_error!),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(job.running ? 'Скрыть' : 'Закрыть'),
        ),
        if (job.running)
          TextButton(
            onPressed: job.cancelled ? null : job.cancel,
            child: const Text('Остановить'),
          )
        else ...[
          TextButton(
            onPressed: _starting ? null : _newPlan,
            child: const Text('Проверить файлы'),
          ),
          if (job.notes == widget.notes &&
              job.scope == widget.scope &&
              job.failed.isNotEmpty)
            FilledButton(
              onPressed: _starting ? null : () => _start(job.failed.toList()),
              child: const Text('Повторить неудачные'),
            ),
        ],
      ],
    );
  }
}
