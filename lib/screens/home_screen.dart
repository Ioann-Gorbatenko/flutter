import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/concert_reminders.dart';
import '../services/schedule_repository.dart';
import '../services/update_service.dart';
import 'choir_basics_screen.dart';
import 'music_screen.dart';
import 'piano_route.dart';
import 'schedule_event_details.dart';
import 'schedule_screen.dart';
import 'settings_support_screen.dart';
import 'sheet_music_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  ScheduleSnapshot? _schedule;
  bool _isLoading = true;
  bool _isStale = false;
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadSchedule();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _listenForConcerts();
      UpdateService.checkForUpdate(context);
    });
  }

  @override
  void dispose() {
    if (ConcertReminders.supported) {
      ConcertReminders.channel.setMethodCallHandler(null);
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _listenForConcerts() async {
    try {
      await ConcertReminders.listen((event) {
        if (mounted) showScheduleEventDetails(context, event);
      });
    } catch (error) {
      debugPrint('Could not open concert from notification: $error');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadSchedule();
  }

  Future<void> _loadSchedule() async {
    if (_isRefreshing) return;
    _isRefreshing = true;
    final cached = await ScheduleRepository.readCache();
    if (!mounted) return;
    if (cached != null) {
      setState(() {
        _schedule = cached;
        _isLoading = false;
      });
    }
    try {
      final fresh = await ScheduleRepository.refresh();
      if (!mounted) return;
      setState(() {
        _schedule = fresh;
        _isStale = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isStale = true);
      if (cached != null) {
        try {
          await ConcertReminders.sync(cached.events);
        } catch (error) {
          debugPrint('Could not restore concert reminders: $error');
        }
      }
    } finally {
      _isRefreshing = false;
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _open(Widget page, {bool refreshSchedule = false}) async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => page));
    if (mounted && refreshSchedule) {
      final updated = await ScheduleRepository.readCache();
      if (mounted &&
          updated != null &&
          updated.updatedAt != _schedule?.updatedAt) {
        setState(() {
          _schedule = updated;
          _isStale = false;
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final upcoming = _schedule?.nearestDay(DateTime.now()) ?? [];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Аккорд'),
        actions: [
          IconButton(
            tooltip: 'Настройки',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => _open(SettingsSupportScreen()),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadSchedule,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Ближайшие события',
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: colors.onPrimaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (_isLoading)
                          const LinearProgressIndicator(
                            semanticsLabel: 'Загрузка расписания',
                          )
                        else if (upcoming.isEmpty)
                          Text(
                            _schedule == null
                                ? 'Расписание пока недоступно'
                                : 'В расписании пока нет предстоящих событий',
                            style: TextStyle(color: colors.onPrimaryContainer),
                          )
                        else ...[
                          Text(
                            toBeginningOfSentenceCase(
                              DateFormat(
                                'EEEE, d MMMM',
                                'ru_RU',
                              ).format(upcoming.first['date'] as DateTime),
                            ),
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: colors.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(height: 8),
                          for (final event in upcoming) _eventCard(event),
                        ],
                        if (_isStale && _schedule != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              'Показано сохранённое расписание',
                              style: TextStyle(
                                color: colors.onPrimaryContainer,
                              ),
                            ),
                          ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: TextButton(
                            onPressed:
                                () => _open(
                                  ScheduleScreen(),
                                  refreshSchedule: true,
                                ),
                            style: TextButton.styleFrom(
                              backgroundColor: colors.surface,
                              foregroundColor: colors.onSurface,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 12,
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.calendar_today_outlined),
                                const SizedBox(width: 12),
                                const Expanded(child: Text('Всё расписание')),
                                const Icon(Icons.chevron_right),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Материалы для репетиции',
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final width =
                        constraints.maxWidth >= 350 &&
                                MediaQuery.textScalerOf(context).scale(16) <= 23
                            ? (constraints.maxWidth - 12) / 2
                            : constraints.maxWidth;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        _sectionCard(
                          width,
                          Icons.menu_book_outlined,
                          'Ноты',
                          'Открыть партитуры',
                          () => _open(SheetMusicScreen()),
                        ),
                        _sectionCard(
                          width,
                          Icons.library_music_outlined,
                          'Музыка',
                          'Послушать записи',
                          () => _open(MusicScreen()),
                        ),
                        _sectionCard(
                          width,
                          Icons.piano_outlined,
                          'Пианино',
                          'Взять нужную ноту',
                          () => openPiano(context),
                        ),
                        _sectionCard(
                          width,
                          Icons.school_outlined,
                          'Хор с нуля',
                          'Подготовиться к первой репетиции',
                          () => ChoirBasicsScreen.open(context),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _eventCard(Map<String, dynamic> event) {
    final meeting = event['meetingTime'] as String?;
    final isConcert = event['type'] == 'concert';
    final isRehearsal = event['type'] == 'rehearsal';
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(
          isConcert
              ? Icons.mic_outlined
              : isRehearsal
              ? Icons.groups_outlined
              : Icons.event_outlined,
        ),
        title: Text(event['title'] as String),
        subtitle: Text(
          [
            'Начало в ${event['eventTime']}',
            if (meeting != null && meeting.isNotEmpty) 'Сбор в $meeting',
            event['eventLocation'] as String,
          ].join('\n'),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => showScheduleEventDetails(context, event),
      ),
    );
  }

  Widget _sectionCard(
    double width,
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap,
  ) {
    final theme = Theme.of(context);
    return SizedBox(
      width: width,
      child: Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: theme.colorScheme.primary),
                const SizedBox(height: 12),
                Text(title, style: theme.textTheme.titleMedium),
                Text(subtitle, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
