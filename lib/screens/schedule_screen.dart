import 'help_screen.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';
import '../services/schedule_repository.dart';
import '../services/user_error_message.dart';
import 'schedule_event_details.dart';

class ScheduleScreen extends StatefulWidget {
  @override
  _ScheduleScreenState createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen>
    with TickerProviderStateMixin {
  // TabController для вкладок
  late TabController _tabController;

  // Данные расписания
  Map<DateTime, List<Map<String, dynamic>>> _eventMarkers = {};
  List<Map<String, dynamic>> _upcomingEvents = [];

  // Состояние загрузки
  bool _isLoading = true;
  bool _isRefreshing = false;
  String _errorMessage = '';
  DateTime? _lastUpdated;
  bool _isUsingCache = false;

  // Для календаря
  CalendarFormat _calendarFormat = CalendarFormat.month;
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadSchedule();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadSchedule() async {
    final cached = await ScheduleRepository.readCache();
    if (!mounted) return;
    if (cached != null) {
      setState(() {
        _applySnapshot(cached);
        _isUsingCache = true;
        _isLoading = false;
      });
    }
    await _fetchEvents();
  }

  void _applySnapshot(ScheduleSnapshot snapshot) {
    final cutoff = DateTime.now().subtract(const Duration(days: 1));
    _eventMarkers = {};
    for (final event in snapshot.events) {
      _eventMarkers.putIfAbsent(event['date'] as DateTime, () => []).add(event);
    }
    _upcomingEvents =
        snapshot.events
            .where((event) => scheduleEventStart(event).isAfter(cutoff))
            .toList()
          ..sort(
            (first, second) =>
                scheduleEventStart(first).compareTo(scheduleEventStart(second)),
          );
    _lastUpdated = snapshot.updatedAt;
  }

  Future<void> _fetchEvents({bool forceRefresh = false}) async {
    if (!mounted || _isRefreshing) return;
    setState(() => _isRefreshing = true);
    try {
      final snapshot = await ScheduleRepository.refresh();
      if (!mounted) return;
      setState(() {
        _applySnapshot(snapshot);
        _errorMessage = '';
        _isUsingCache = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = userErrorMessage(
          error,
          'Не удалось обновить расписание',
        );
        _isUsingCache = _lastUpdated != null;
      });
      if (forceRefresh) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_errorMessage)));
      }
    } finally {
      if (mounted) {
        setState(() {
          _isRefreshing = false;
          _isLoading = false;
        });
      }
    }
  }

  void _refreshData() => _fetchEvents(forceRefresh: true);

  /// Возвращает цвет для типа события
  Color _getTypeColor(String type) {
    switch (type) {
      case 'concert':
        return Colors.red;
      case 'rehearsal':
        return Colors.blue;
      case 'other':
        return Colors.purple;
      default:
        return Colors.grey;
    }
  }

  /// Возвращает декорацию для сегодняшнего дня
  Decoration _getTodayDecoration() {
    final today = DateTime.now();
    final eventsToday =
        _eventMarkers[DateTime(today.year, today.month, today.day)] ?? [];

    if (eventsToday.isEmpty) {
      return BoxDecoration(
        color: Colors.grey.withOpacity(0.3),
        shape: BoxShape.circle,
      );
    }

    // Собираем уникальные типы событий
    final types = eventsToday.map((e) => e['type'] as String).toSet();
    final hasConcert = types.contains('concert');
    final hasRehearsal = types.contains('rehearsal');
    final hasOther = types.contains('other');

    // Определяем цвета для градиента (максимум 2)
    List<Color> gradientColors = [];

    if (hasConcert && hasRehearsal) {
      gradientColors = [Colors.red, Colors.blue];
    } else if (hasConcert && hasOther) {
      gradientColors = [Colors.red, Colors.purple];
    } else if (hasRehearsal && hasOther) {
      gradientColors = [Colors.blue, Colors.purple];
    } else if (hasConcert) {
      gradientColors = [Colors.red];
    } else if (hasRehearsal) {
      gradientColors = [Colors.blue];
    } else if (hasOther) {
      gradientColors = [Colors.purple];
    } else {
      gradientColors = [Colors.grey];
    }

    // Если 2 цвета - градиент, если 1 - сплошной цвет
    if (gradientColors.length >= 2) {
      return BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.green, width: 2),
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: gradientColors.map((c) => c.withOpacity(0.5)).toList(),
        ),
      );
    } else {
      return BoxDecoration(
        color: gradientColors.first.withOpacity(0.5),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.green, width: 2),
      );
    }
  }

  /// Возвращает декорацию для выбранного дня
  Decoration _getSelectedDayDecoration(DateTime? day) {
    if (day == null) return BoxDecoration();

    final dateKey = DateTime(day.year, day.month, day.day);
    final events = _eventMarkers[dateKey] ?? [];

    if (events.isEmpty) {
      return BoxDecoration(color: Colors.grey.shade300, shape: BoxShape.circle);
    }

    // Собираем уникальные типы событий
    final types = events.map((e) => e['type'] as String).toSet();
    final hasConcert = types.contains('concert');
    final hasRehearsal = types.contains('rehearsal');
    final hasOther = types.contains('other');

    // Определяем цвета для градиента (максимум 2)
    List<Color> gradientColors = [];

    if (hasConcert && hasRehearsal) {
      gradientColors = [Colors.red, Colors.blue];
    } else if (hasConcert && hasOther) {
      gradientColors = [Colors.red, Colors.purple];
    } else if (hasRehearsal && hasOther) {
      gradientColors = [Colors.blue, Colors.purple];
    } else if (hasConcert) {
      gradientColors = [Colors.red];
    } else if (hasRehearsal) {
      gradientColors = [Colors.blue];
    } else if (hasOther) {
      gradientColors = [Colors.purple];
    } else {
      gradientColors = [Colors.grey];
    }

    // Если 2 цвета - градиент, если 1 - сплошной цвет
    if (gradientColors.length >= 2) {
      return BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: gradientColors.map((c) => c.withOpacity(0.5)).toList(),
        ),
      );
    } else {
      return BoxDecoration(
        color: gradientColors.first.withOpacity(0.5),
        shape: BoxShape.circle,
      );
    }
  }

  /// Строит ячейку календаря с маркерами
  Widget _buildCalendarCell(
    BuildContext context,
    DateTime day,
    List<Map<String, dynamic>> events,
  ) {
    return Container(
      alignment: Alignment.center,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            day.day.toString(),
            style: TextStyle(
              fontSize: 16,
              fontWeight:
                  isSameDay(day, _selectedDay)
                      ? FontWeight.bold
                      : FontWeight.normal,
            ),
          ),
          if (events.isNotEmpty) SizedBox(height: 4),
          if (events.isNotEmpty)
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 1,
              runSpacing: 1,
              children: [
                for (int i = 0; i < events.length && i < 3; i++)
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: _getTypeColor(events[i]['type']),
                      shape: BoxShape.circle,
                    ),
                  ),
                if (events.length > 3)
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  void _showEventDetails(Map<String, dynamic> event) =>
      showScheduleEventDetails(context, event);

  /// Показывает события на выбранный день
  void _showEventDetailsForDay(DateTime day) {
    final dateKey = DateTime(day.year, day.month, day.day);
    final events = _eventMarkers[dateKey] ?? [];

    if (events.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('На этот день нет запланированных событий'),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    // Сортируем события внутри дня по времени
    events.sort((a, b) {
      final timeA = scheduleEventStart(a);
      final timeB = scheduleEventStart(b);
      return timeA.compareTo(timeB);
    });

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            'События на ${DateFormat('d MMMM yyyy', 'ru_RU').format(dateKey)}',
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final event in events)
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: _getTypeColor(event['type']),
                      child: Icon(
                        event['type'] == 'concert'
                            ? Icons.music_note
                            : (event['type'] == 'rehearsal'
                                ? Icons.mic
                                : Icons.event),
                        size: 18,
                        color: Colors.white,
                      ),
                    ),
                    title: Text(event['title']),
                    subtitle: Text(
                      '${event['eventTime']} · ${event['eventLocation']}',
                    ),
                    onTap: () {
                      Navigator.of(context).pop();
                      _showEventDetails(event);
                    },
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Закрыть'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Расписание'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [Tab(text: 'Календарь'), Tab(text: 'Список')],
        ),
        actions: [
          const HelpButton(HelpTopic.schedule),
          Tooltip(
            message:
                _lastUpdated == null
                    ? 'Обновить расписание'
                    : _isUsingCache
                    ? 'Данные могут быть устаревшими\nПоследнее обновление: ${DateFormat('dd.MM.yyyy HH:mm').format(_lastUpdated!)}'
                    : 'Данные актуальны на ${DateFormat('dd.MM.yyyy HH:mm').format(_lastUpdated!)}',
            child: IconButton(
              icon:
                  _isUsingCache
                      ? Icon(Icons.warning_amber_rounded, color: Colors.orange)
                      : Icon(Icons.update, color: Colors.green),
              onPressed: _isLoading || _isRefreshing ? null : _refreshData,
            ),
          ),
        ],
      ),
      body:
          _isLoading
              ? const Center(child: CircularProgressIndicator())
              : Column(
                children: [
                  if (_errorMessage.isNotEmpty && !_isUsingCache)
                    Container(
                      color: Colors.red.withOpacity(0.1),
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        _errorMessage,
                        style: const TextStyle(color: Colors.red, fontSize: 14),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  if (_isUsingCache)
                    Container(
                      color: Colors.orange.withOpacity(0.1),
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            color: Colors.orange,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Показаны данные от ${_lastUpdated != null ? DateFormat('dd.MM.yyyy HH:mm').format(_lastUpdated!) : 'неизвестно'}\n'
                              'Подключитесь к интернету для обновления',
                              style: TextStyle(
                                color: Colors.orange,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: TabBarView(
                      controller: _tabController,
                      children: [
                        // Вкладка 1: Календарь
                        TableCalendar<Map<String, dynamic>>(
                          firstDay: DateTime.utc(2020, 1, 1),
                          lastDay: DateTime.utc(2030, 12, 31),
                          locale: 'ru_RU',
                          focusedDay: _focusedDay,
                          calendarFormat: _calendarFormat,
                          startingDayOfWeek: StartingDayOfWeek.monday,
                          selectedDayPredicate:
                              (day) => isSameDay(_selectedDay, day),
                          onDaySelected: (selectedDay, focusedDay) {
                            setState(() {
                              _selectedDay = selectedDay;
                              _focusedDay = focusedDay;
                            });
                            _showEventDetailsForDay(selectedDay);
                          },
                          eventLoader: (day) {
                            final dateKey = DateTime(
                              day.year,
                              day.month,
                              day.day,
                            );
                            return _eventMarkers[dateKey] ?? [];
                          },
                          calendarStyle: CalendarStyle(
                            outsideDaysVisible: false,
                            todayDecoration: _getTodayDecoration(),
                            selectedDecoration: _getSelectedDayDecoration(
                              _selectedDay,
                            ),
                            defaultTextStyle: TextStyle(fontSize: 16),
                            weekendTextStyle: const TextStyle(
                              color: Colors.red,
                            ),
                            markersMaxCount: 0,
                          ),
                          daysOfWeekStyle: DaysOfWeekStyle(
                            weekdayStyle: TextStyle(
                              color:
                                  Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? Colors.white70
                                      : Colors.black87,
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                            weekendStyle: TextStyle(
                              color:
                                  Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? Colors.redAccent.shade200
                                      : Colors.red,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                          headerStyle: const HeaderStyle(
                            titleCentered: true,
                            formatButtonVisible: false,
                            titleTextStyle: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                            headerPadding: EdgeInsets.only(bottom: 8),
                          ),
                          calendarBuilders: CalendarBuilders(
                            defaultBuilder: (context, day, events) {
                              final dateKey = DateTime(
                                day.year,
                                day.month,
                                day.day,
                              );
                              final dayEvents = _eventMarkers[dateKey] ?? [];
                              return _buildCalendarCell(
                                context,
                                day,
                                dayEvents,
                              );
                            },
                          ),
                        ),
                        // Вкладка 2: Список событий
                        _upcomingEvents.isEmpty
                            ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24.0),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      _isUsingCache
                                          ? Icons.cloud_off
                                          : Icons.event_available,
                                      size: 64,
                                      color:
                                          _isUsingCache
                                              ? Colors.orange
                                              : Colors.grey,
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      _isUsingCache
                                          ? 'Нет предстоящих событий в памяти'
                                          : 'Нет предстоящих событий',
                                      style: TextStyle(
                                        fontSize: 18,
                                        color:
                                            Theme.of(
                                              context,
                                            ).colorScheme.onSurfaceVariant,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                    if (_isUsingCache)
                                      const SizedBox(height: 8),
                                    if (_isUsingCache)
                                      Text(
                                        'Подключитесь к интернету для загрузки актуального расписания',
                                        style: TextStyle(
                                          fontSize: 14,
                                          color:
                                              Theme.of(
                                                context,
                                              ).colorScheme.onSurfaceVariant,
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                  ],
                                ),
                              ),
                            )
                            : ListView.builder(
                              padding: const EdgeInsets.all(8.0),
                              itemCount: _upcomingEvents.length,
                              itemBuilder: (context, index) {
                                final event = _upcomingEvents[index];
                                final eventDateTime = scheduleEventStart(event);
                                final isToday = isSameDay(
                                  event['date'],
                                  DateTime.now(),
                                );
                                final isFuture = eventDateTime.isAfter(
                                  DateTime.now(),
                                );

                                return Card(
                                  margin: const EdgeInsets.symmetric(
                                    vertical: 4,
                                  ),
                                  child: ListTile(
                                    leading: CircleAvatar(
                                      backgroundColor: _getTypeColor(
                                        event['type'],
                                      ),
                                      child: Icon(
                                        event['type'] == 'concert'
                                            ? Icons.music_note
                                            : (event['type'] == 'rehearsal'
                                                ? Icons.mic
                                                : Icons.event),
                                        size: 20,
                                        color: Colors.white,
                                      ),
                                    ),
                                    title: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            event['title'],
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (isToday)
                                          Container(
                                            margin: const EdgeInsets.only(
                                              left: 8,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color:
                                                  Theme.of(context)
                                                      .colorScheme
                                                      .tertiaryContainer,
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              'СЕГОДНЯ',
                                              style: TextStyle(
                                                fontSize: 10,
                                                color:
                                                    Theme.of(context)
                                                        .colorScheme
                                                        .onTertiaryContainer,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    subtitle: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${DateFormat('d MMMM yyyy', 'ru_RU').format(event['date'])} в ${event['eventTime']}',
                                          style: TextStyle(
                                            color:
                                                isFuture
                                                    ? null
                                                    : Theme.of(context)
                                                        .colorScheme
                                                        .onSurfaceVariant,
                                            fontWeight:
                                                isFuture
                                                    ? FontWeight.normal
                                                    : FontWeight.w300,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Row(
                                          children: [
                                            Icon(
                                              Icons.location_on,
                                              size: 16,
                                              color:
                                                  Theme.of(context)
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                            ),
                                            const SizedBox(width: 4),
                                            Expanded(
                                              child: Text(
                                                event['eventLocation'],
                                                style: TextStyle(
                                                  color:
                                                      Theme.of(context)
                                                          .colorScheme
                                                          .onSurfaceVariant,
                                                  fontSize: 13,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                    trailing: Icon(
                                      Icons.chevron_right,
                                      color:
                                          Theme.of(
                                            context,
                                          ).colorScheme.onSurfaceVariant,
                                    ),
                                    onTap: () => _showEventDetails(event),
                                  ),
                                );
                              },
                            ),
                      ],
                    ),
                  ),
                ],
              ),
    );
  }
}
