import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'music_player_controls.dart';

import '../services/pdf_sequence.dart';

class PdfSequenceView extends StatefulWidget {
  const PdfSequenceView({super.key, required this.sequence});

  final PdfSequence sequence;

  @override
  State<PdfSequenceView> createState() => _PdfSequenceViewState();
}

class _PdfSequenceViewState extends State<PdfSequenceView> {
  final _scroll = ScrollController();
  List<double> _offsets = [];
  int _current = 0;
  double? _layoutWidth;
  bool _controls = true;
  bool _awake = false;
  PdfSequence get _sequence => widget.sequence;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_scrolled);
  }

  @override
  void dispose() {
    if (_awake) PdfDevice.keepAwake(false);
    if (!_controls) PdfDevice.fullscreen(false);
    _scroll.dispose();
    super.dispose();
  }

  void _scrolled() {
    if (_offsets.isEmpty) return;
    final position = _scroll.offset + _scroll.position.viewportDimension * 0.18;
    var low = 0;
    var high = _offsets.length - 1;
    while (low < high) {
      final mid = (low + high + 1) ~/ 2;
      if (_offsets[mid] <= position) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    if (low != _current) setState(() => _current = low);
  }

  void _goTo(int score) {
    if (!_scroll.hasClients || score < 0 || score >= _sequence.starts.length)
      return;
    final page = _sequence.starts[score];
    _scroll.jumpTo(
      _offsets[page].clamp(0, _scroll.position.maxScrollExtent).toDouble(),
    );
    if (_current != page) setState(() => _current = page);
  }

  Future<void> _contents() async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      builder:
          (context) => SafeArea(
            child: ListView.builder(
              itemCount: _sequence.scores.length,
              itemBuilder:
                  (_, index) => ListTile(
                    title: Text(_sequence.scores[index].title),
                    subtitle: Text(
                      'Со страницы ${_sequence.starts[index] + 1}',
                    ),
                    onTap: () => Navigator.pop(context, index),
                  ),
            ),
          ),
    );
    if (mounted && selected != null) _goTo(selected);
  }

  void _showControls(bool show) {
    setState(() => _controls = show);
    PdfDevice.fullscreen(!show);
  }

  @override
  Widget build(BuildContext context) {
    final score = _sequence.pages[_current].score;
    return Scaffold(
      appBar:
          _controls
              ? AppBar(
                title: Text(
                  _sequence.scores[score].title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                actions: [
                  IconButton(
                    onPressed: _contents,
                    icon: const Icon(Icons.list_alt),
                    tooltip: 'Оглавление',
                  ),
                  IconButton(
                    icon: Icon(
                      _awake ? Icons.light_mode : Icons.light_mode_outlined,
                    ),
                    tooltip:
                        _awake ? 'Разрешить гашение экрана' : 'Не гасить экран',
                    onPressed: () {
                      setState(() => _awake = !_awake);
                      PdfDevice.keepAwake(_awake);
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.fullscreen),
                    tooltip: 'Скрыть элементы управления',
                    onPressed: () => _showControls(false),
                  ),
                ],
              )
              : null,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth.clamp(1.0, 1000.0).toDouble();
            final resized = _layoutWidth != null && _layoutWidth != width;
            _layoutWidth = width;
            var offset = 0.0;
            _offsets = [
              for (final page in _sequence.pages)
                (() {
                  final start = offset;
                  offset += page.ratio * width + 8;
                  return start;
                })(),
            ];
            if (resized) {
              final page = _current;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted || !_scroll.hasClients || _layoutWidth != width)
                  return;
                _scroll.jumpTo(
                  _offsets[page]
                      .clamp(0, _scroll.position.maxScrollExtent)
                      .toDouble(),
                );
              });
            }
            return ListView.builder(
              controller: _scroll,
              itemCount: _sequence.pages.length,
              itemExtentBuilder:
                  (index, _) => width * _sequence.pages[index].ratio + 8,
              itemBuilder: (context, index) {
                final page = _sequence.pages[index];
                return Center(
                  child: SizedBox(
                    width: width,
                    height: width * page.ratio + 8,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _PageImage(
                        path: _sequence.scores[page.score].path,
                        page: page.page,
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
      bottomNavigationBar:
          _controls
              ? SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const MusicMiniPlayer(showNotes: false),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          tooltip: 'Предыдущее произведение',
                          icon: const Icon(Icons.skip_previous),
                          onPressed: score == 0 ? null : () => _goTo(score - 1),
                        ),
                        Flexible(
                          child: Text(
                            '${_current + 1} / ${_sequence.pages.length}',
                          ),
                        ),
                        IconButton(
                          tooltip: 'Следующее произведение',
                          icon: const Icon(Icons.skip_next),
                          onPressed:
                              score + 1 == _sequence.scores.length
                                  ? null
                                  : () => _goTo(score + 1),
                        ),
                      ],
                    ),
                  ],
                ),
              )
              : null,
      floatingActionButton:
          _controls
              ? null
              : FloatingActionButton.small(
                tooltip: 'Показать элементы управления',
                onPressed: () => _showControls(true),
                child: const Icon(Icons.fullscreen_exit),
              ),
    );
  }
}

class _PageImage extends StatefulWidget {
  const _PageImage({required this.path, required this.page});
  final String path;
  final int page;

  @override
  State<_PageImage> createState() => _PageImageState();
}

class _PageImageState extends State<_PageImage> {
  late Future<Uint8List> _image = PdfDevice.render(widget.path, widget.page);
  final _zoom = TransformationController();
  bool _zoomed = false;

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
    future: _image,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Center(
          child: TextButton(
            onPressed:
                () => setState(
                  () => _image = PdfDevice.render(widget.path, widget.page),
                ),
            child: const Text('Не удалось показать страницу. Повторить'),
          ),
        );
      }
      final bytes = snapshot.data;
      if (bytes == null)
        return const Center(child: CircularProgressIndicator());
      return InteractiveViewer(
        transformationController: _zoom,
        panEnabled: _zoomed,
        onInteractionEnd: (_) {
          final zoomed = _zoom.value.getMaxScaleOnAxis() > 1.01;
          if (_zoomed != zoomed) setState(() => _zoomed = zoomed);
        },
        maxScale: 4,
        child: SizedBox.expand(child: Image.memory(bytes, fit: BoxFit.contain)),
      );
    },
  );
}
