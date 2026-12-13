import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:provider/provider.dart';

import '../services/catalog_availability.dart';
import '../services/music_playback.dart';
import '../services/pdf_sequence.dart';
import '../services/user_error_message.dart';
import 'music_player_controls.dart';
import 'music_selector_screen.dart';
import 'pdf_sequence_view.dart';

/// Экран просмотра PDF нот с возможностью выбора музыки через свайп
/// Поддерживает мини-плеер для воспроизведения выбранного трека
class PDFViewerScreen extends StatefulWidget {
  final String pdfPath;
  final String title;
  final Object? itemId;
  final Map<String, dynamic>? work;
  final List<Map<String, dynamic>> audioTracks;
  final Future<String> Function()? repair;
  final PdfSequence? sequence;

  const PDFViewerScreen({
    super.key,
    required this.pdfPath,
    required this.title,
    required this.audioTracks,
    this.itemId,
    this.work,
    this.repair,
  }) : sequence = null;

  const PDFViewerScreen.sequence({
    super.key,
    required PdfSequence this.sequence,
    required this.title,
  }) : pdfPath = '',
       audioTracks = const [],
       itemId = null,
       work = null,
       repair = null;

  @override
  State<PDFViewerScreen> createState() => _PDFViewerScreenState();
}

class _PDFViewerScreenState extends State<PDFViewerScreen> {
  double _edgeSwipeStartX = 0;
  bool _pdfFailed = false;
  bool _repairing = false;
  bool _controls = true;
  bool _awake = false;
  bool _selectingTrack = false;
  int? _page;
  int? _pages;
  late String _pdfPath = widget.pdfPath;

  Future<void> _repairPdf() async {
    final repair = widget.repair;
    if (repair == null || _repairing) return;
    setState(() {
      _repairing = true;
      _pdfFailed = true;
    });
    try {
      final path = await repair();
      if (!mounted) return;
      setState(() {
        _pdfPath = path;
        _pdfFailed = false;
        _page = null;
        _pages = null;
      });
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              userErrorMessage(error, 'Не удалось скачать ноты заново'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _repairing = false);
    }
  }

  /// Открывает экран выбора музыки
  Future<void> _openMusicSelector() async {
    if (_selectingTrack) return;
    _selectingTrack = true;
    try {
      await _chooseTrack();
    } finally {
      _selectingTrack = false;
    }
  }

  Future<void> _chooseTrack() async {
    var offline = const CatalogAvailability();
    try {
      offline = await CatalogAvailability.read();
    } catch (error) {
      debugPrint('Could not scan offline files: $error');
    }
    if (!mounted) return;
    final selectedTrack = await Navigator.push<Map<String, dynamic>>(
      context,
      CupertinoPageRoute(
        builder:
            (context) => MusicSelectorScreen(
              tracks: widget.audioTracks,
              noteTitle: widget.title,
              noteId: widget.itemId,
              offline: offline,
            ),
      ),
    );

    if (selectedTrack?['url'] case final String url when mounted) {
      unawaited(
        context.read<MusicPlayback>().select(
          widget.work ??
              {
                'id': widget.itemId,
                'title': widget.title,
                'audio': widget.audioTracks,
              },
          url,
          toggle: false,
        ),
      );
    }
  }

  @override
  void dispose() {
    if (_awake) PdfDevice.keepAwake(false);
    if (!_controls) PdfDevice.fullscreen(false);
    super.dispose();
  }

  void _showControls(bool show) {
    setState(() => _controls = show);
    PdfDevice.fullscreen(!show);
  }

  @override
  Widget build(BuildContext context) {
    final sequence = widget.sequence;
    if (sequence != null) return PdfSequenceView(sequence: sequence);
    return Scaffold(
      appBar:
          _controls
              ? AppBar(
                title: Text(
                  _pages == null
                      ? widget.title
                      : '${widget.title} · ${_page ?? 1}/$_pages',
                ),
                actions: [
                  if (PdfDevice.supported)
                    IconButton(
                      icon: Icon(
                        _awake ? Icons.light_mode : Icons.light_mode_outlined,
                      ),
                      tooltip:
                          _awake
                              ? 'Разрешить гашение экрана'
                              : 'Не гасить экран',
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
                  if (widget.audioTracks.isNotEmpty)
                    IconButton(
                      icon: Icon(Icons.music_note, size: 28),
                      onPressed: _openMusicSelector,
                      tooltip: 'Выбрать музыку',
                    ),
                ],
              )
              : null,
      body: Stack(
        children: [
          // Основной контент (столбец с PDF и плеером)
          Column(
            children: [
              // PDF View с подсказкой свайпа
              Expanded(
                child: Stack(
                  children: [
                    if (_pdfFailed)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'Не удалось открыть PDF.',
                                textAlign: TextAlign.center,
                              ),
                              if (widget.repair != null)
                                TextButton(
                                  onPressed: _repairing ? null : _repairPdf,
                                  child: Text(
                                    _repairing
                                        ? 'Скачиваем…'
                                        : 'Скачать заново',
                                  ),
                                ),
                            ],
                          ),
                        ),
                      )
                    else
                      PDFView(
                        filePath: _pdfPath,
                        onRender: (pages) {
                          if (mounted) setState(() => _pages = pages);
                        },
                        onPageChanged: (page, total) {
                          if (mounted)
                            setState(() {
                              _page = page == null ? null : page + 1;
                              _pages = total;
                            });
                        },
                        enableSwipe: true,
                        swipeHorizontal: false,
                        autoSpacing: false,
                        pageFling: false,
                        pageSnap: false,
                        fitPolicy: FitPolicy.BOTH,
                        onError: (error) {
                          debugPrint('PDF load failed: $error');
                          if (mounted) setState(() => _pdfFailed = true);
                        },
                        onPageError: (page, error) {
                          debugPrint('PDF page $page failed: $error');
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: const Text(
                                  'Не удалось показать одну из страниц PDF.',
                                ),
                                action:
                                    widget.repair == null
                                        ? null
                                        : SnackBarAction(
                                          label: 'Скачать заново',
                                          onPressed: _repairPdf,
                                        ),
                              ),
                            );
                          }
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),

          // Свайп от правого края открывает список записей.
          if (_controls && widget.audioTracks.isNotEmpty)
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: 32,
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (event) {
                  _edgeSwipeStartX = event.position.dx;
                },
                onPointerUp: (event) {
                  final deltaX = _edgeSwipeStartX - event.position.dx;

                  // свайп справа → влево
                  if (deltaX > 40) {
                    _openMusicSelector();
                  }
                },
                child: const SizedBox.expand(),
              ),
            ),
        ],
      ),
      bottomNavigationBar:
          _controls
              ? const SafeArea(
                top: false,
                child: MusicMiniPlayer(showNotes: false),
              )
              : null,
      floatingActionButton:
          !_controls
              ? FloatingActionButton.small(
                tooltip: 'Показать элементы управления',
                onPressed: () => _showControls(true),
                child: const Icon(Icons.fullscreen_exit),
              )
              : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
    );
  }
}
