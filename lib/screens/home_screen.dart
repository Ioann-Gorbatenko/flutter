import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/concert_reminders.dart';
import '../services/music_playback.dart' show musicArtwork;
import '../services/schedule_state.dart';
import '../services/update_service.dart';
import 'app_section.dart';
import 'choir_basics_screen.dart';
import 'home_library.dart';
import 'home_schedule.dart';
import 'music_screen.dart';
import 'piano_route.dart';
import 'schedule_event_details.dart';
import 'schedule_screen.dart';
import 'settings_support_screen.dart';
import 'sheet_music_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.onOpenSection});

  final ValueChanged<AppSection>? onOpenSection;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final _schedule = context.read<ScheduleState>();
  late final _clock = ValueNotifier(_schedule.now);
  Timer? _timer;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onStateChange: (_) => _updateClock());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _listenForConcerts();
      UpdateService.checkForUpdate(context);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateClock();
  }

  void _updateClock() {
    final state = WidgetsBinding.instance.lifecycleState;
    if (TickerMode.of(context) &&
        (state == null || state == AppLifecycleState.resumed)) {
      _clock.value = _schedule.now;
      _timer ??= Timer.periodic(const Duration(seconds: 15), (_) {
        _clock.value = _schedule.now;
      });
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _timer?.cancel();
    _clock.dispose();
    if (ConcertReminders.supported) {
      ConcertReminders.channel.setMethodCallHandler(null);
    }
    super.dispose();
  }

  Future<void> _listenForConcerts() async {
    try {
      await ConcertReminders.listen((event) {
        if (mounted) showScheduleEventDetails(context, event);
      });
    } catch (error) {
      debugPrint('Could not open schedule event: $error');
    }
  }

  void _open(AppSection section, Widget Function() page) {
    final select = widget.onOpenSection;
    if (select != null) {
      select(section);
    } else {
      Navigator.of(
        context,
      ).push<void>(MaterialPageRoute(builder: (_) => page()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                musicArtwork,
                width: 30,
                height: 30,
                excludeFromSemantics: true,
              ),
            ),
            const SizedBox(width: 10),
            const Text('Аккорд'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Настройки',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => _open(AppSection.more, SettingsSupportScreen.new),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _schedule.refresh,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              children: [
                HomeSchedule(
                  clock: _clock,
                  onOpenSchedule:
                      () => _open(AppSection.schedule, ScheduleScreen.new),
                ),
                const SizedBox(height: 24),
                Text('Быстрый доступ', style: theme.textTheme.titleLarge),
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final twoColumns =
                        constraints.maxWidth >= 312 &&
                        MediaQuery.textScalerOf(context).scale(16) <= 23;
                    final width =
                        twoColumns
                            ? (constraints.maxWidth - 10) / 2
                            : constraints.maxWidth;
                    return Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        _quickLink(
                          width,
                          Icons.menu_book_outlined,
                          'Ноты',
                          'Открыть партитуры',
                          () => _open(AppSection.notes, SheetMusicScreen.new),
                        ),
                        _quickLink(
                          width,
                          Icons.library_music_outlined,
                          'Музыка',
                          'Послушать записи',
                          () => _open(AppSection.music, MusicScreen.new),
                        ),
                        _quickLink(
                          width,
                          Icons.piano_outlined,
                          'Пианино',
                          'Взять нужную ноту',
                          () => openPiano(context),
                        ),
                        _quickLink(
                          width,
                          Icons.school_outlined,
                          'Хор с нуля',
                          'Подготовиться к репетиции',
                          () => ChoirBasicsScreen.open(context),
                        ),
                      ],
                    );
                  },
                ),
                const HomeLibrary(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _quickLink(
    double width,
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SizedBox(
      width: width,
      child: Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: colors.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.secondaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Icon(
                      icon,
                      size: 22,
                      color: colors.onSecondaryContainer,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: colors.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
