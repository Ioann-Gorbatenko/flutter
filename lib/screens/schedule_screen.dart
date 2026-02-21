import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_application_1/services/yandex_disk_service.dart';
import 'dart:convert';

class ScheduleScreen extends StatefulWidget {
  @override
  _ScheduleScreenState createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen>
    with TickerProviderStateMixin {
  // TabController для вкладок
  late TabController _tabController;

  // Данные расписания
  List<Map<String, dynamic>> _events = [];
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

  // Константы
  static const String _jsonPublicUrl =
      "https://disk.yandex.ru/d/2VqiMia3NJhzlQ";
  static const String _jsonFileName =
      'shedule.json'; // Опечатка в названии файла (как на диске)
  static const String _cacheKey = 'cached_schedule_data';
  static const String _cacheTimestampKey = 'cached_schedule_timestamp';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);

    // 1. Сразу показываем кэш (если есть)
    _loadFromCache().then((hasCache) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isUsingCache = hasCache;
        });
      }

      // 2. Параллельно пытаемся загрузить свежие данные
      _fetchEvents(forceRefresh: false);
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  /// Загружает данные из кэша (SharedPreferences)
  Future<bool> _loadFromCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedJson = prefs.getString(_cacheKey);
      final timestampStr = prefs.getString(_cacheTimestampKey);

      if (cachedJson != null && timestampStr != null) {
        final data = jsonDecode(cachedJson) as Map<String, dynamic>;
        final events =
            (data['items'] as List)
                .map<Map<String, dynamic>>((e) => Map<String, dynamic>.from(e))
                .toList();

        // Конвертируем даты из ISO строк
        for (final event in events) {
          if (event['date'] is String) {
            event['date'] = DateTime.parse(event['date']);
          }
        }

        // Формируем маркеры для календаря
        final markers = <DateTime, List<Map<String, dynamic>>>{};
        for (final event in events) {
          final date = DateTime(
            event['date'].year,
            event['date'].month,
            event['date'].day,
          );
          markers.putIfAbsent(date, () => []).add(event);
        }

        // Формируем список предстоящих событий
        final now = DateTime.now();
        final upcoming =
            events
                .where(
                  (e) =>
                      (e['date'] as DateTime).isAfter(
                        now.subtract(const Duration(days: 1)),
                      ) ||
                      isSameDay(e['date'], now),
                )
                .toList()
              ..sort(
                (a, b) =>
                    (a['date'] as DateTime).compareTo(b['date'] as DateTime),
              );

        // Обновляем состояние
        if (mounted) {
          setState(() {
            _events = events;
            _eventMarkers = markers;
            _upcomingEvents = upcoming;
            _lastUpdated = DateTime.parse(timestampStr);
          });
        }

        return true;
      }
    } catch (e) {
      print('Ошибка загрузки кэша: $e');
    }
    return false;
  }

  /// Сохраняет данные в кэш
  Future<void> _saveToCache(List<Map<String, dynamic>> events) async {
    try {
      // Подготавливаем данные для сохранения (конвертируем даты в ISO)
      final itemsToSave =
          events.map((e) {
            return {
              'id': e['id'],
              'title': e['title'],
              'date': (e['date'] as DateTime).toIso8601String(),
              'location': e['location'],
              'description': e['description'],
              'type': e['type'],
            };
          }).toList();

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, jsonEncode({'items': itemsToSave}));
      await prefs.setString(
        _cacheTimestampKey,
        DateTime.now().toIso8601String(),
      );

      if (mounted) {
        setState(() {
          _lastUpdated = DateTime.now();
          _isUsingCache = false;
        });
      }
    } catch (e) {
      print('Ошибка сохранения кэша: $e');
    }
  }

  /// Загружает данные из интернета
  Future<void> _fetchEvents({bool forceRefresh = false}) async {
    if (!forceRefresh && _isRefreshing) return;

    setState(() => _isRefreshing = true);

    try {
      // Проверяем интернет (но не прерываем выполнение если его нет!)
      final connectivityResult = await Connectivity().checkConnectivity();
      final hasInternet = connectivityResult.any(
        (result) => result != ConnectivityResult.none,
      );

      if (!hasInternet) {
        if (!forceRefresh) {
          // При фоновой загрузке просто завершаем без ошибки
          setState(() => _isRefreshing = false);
          return;
        }
        throw Exception('Нет подключения к интернету');
      }

      // Загружаем данные с Яндекс.Диска
      final bytes = await YandexDiskService.fetchFileFromFolder(
        _jsonPublicUrl,
        _jsonFileName,
      );

      final jsonStr = utf8.decode(bytes);
      final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
      final items = (decoded['items'] ?? []) as List;

      final events =
          items.map<Map<String, dynamic>>((e) {
            return {
              'id': e['id'],
              'title': e['title'] ?? 'Без названия',
              'date': DateTime.parse(e['date']),
              'location': e['location'] ?? 'Не указано',
              'description': e['description'] ?? 'Нет описания',
              'type': e['type'] ?? 'unknown',
            };
          }).toList();

      // Формируем маркеры для календаря
      final markers = <DateTime, List<Map<String, dynamic>>>{};
      for (final event in events) {
        final date = DateTime(
          event['date'].year,
          event['date'].month,
          event['date'].day,
        );
        markers.putIfAbsent(date, () => []).add(event);
      }

      // Формируем список предстоящих событий
      final now = DateTime.now();
      final upcoming =
          events
              .where(
                (e) =>
                    (e['date'] as DateTime).isAfter(
                      now.subtract(const Duration(days: 1)),
                    ) ||
                    isSameDay(e['date'], now),
              )
              .toList()
            ..sort(
              (a, b) =>
                  (a['date'] as DateTime).compareTo(b['date'] as DateTime),
            );

      // Сохраняем в кэш
      await _saveToCache(events);

      // Обновляем состояние
      if (mounted) {
        setState(() {
          _events = events;
          _eventMarkers = markers;
          _upcomingEvents = upcoming;
          _errorMessage = '';
          _isUsingCache = false;
        });
      }
    } catch (e) {
      if (mounted && forceRefresh) {
        setState(() {
          _errorMessage =
              'Не удалось обновить данные: ${e.toString().split('\n').first}';
        });

        // Показываем уведомление пользователю
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_errorMessage),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 3),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isRefreshing = false);
      }
    }
  }

  /// Обновляет данные по кнопке "Обновить"
  void _refreshData() {
    _fetchEvents(forceRefresh: true);
  }

  /// Возвращает декорацию для сегодняшнего дня
  BoxDecoration _getTodayDecoration() {
    final today = DateTime.now();
    final eventsToday =
        _eventMarkers[DateTime(today.year, today.month, today.day)] ?? [];

    final hasConcert = eventsToday.any((e) => e['type'] == 'concert');
    final hasRehearsal = eventsToday.any((e) => e['type'] == 'rehearsal');

    if (hasConcert && hasRehearsal) {
      return BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.green, width: 2),
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Colors.red.withOpacity(0.3), Colors.blue.withOpacity(0.3)],
        ),
      );
    } else if (hasConcert) {
      return BoxDecoration(
        color: Colors.red.withOpacity(0.3),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.green, width: 2),
      );
    } else if (hasRehearsal) {
      return BoxDecoration(
        color: Colors.blue.withOpacity(0.3),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.green, width: 2),
      );
    }

    return BoxDecoration(
      color: Colors.green.withOpacity(0.3),
      shape: BoxShape.circle,
    );
  }

  /// Возвращает декорацию для выбранного дня
  BoxDecoration _getSelectedDayDecoration(DateTime? day) {
    if (day == null) return BoxDecoration();

    final dateKey = DateTime(day.year, day.month, day.day);
    final events = _eventMarkers[dateKey] ?? [];

    if (events.isEmpty) {
      return BoxDecoration(color: Colors.grey.shade300, shape: BoxShape.circle);
    }

    final hasConcert = events.any((e) => e['type'] == 'concert');
    final hasRehearsal = events.any((e) => e['type'] == 'rehearsal');

    if (hasConcert && hasRehearsal) {
      return BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Colors.red.withOpacity(0.5), Colors.blue.withOpacity(0.5)],
          stops: [0.5, 0.5],
        ),
      );
    } else if (hasConcert) {
      return BoxDecoration(
        color: Colors.red.withOpacity(0.5),
        shape: BoxShape.circle,
      );
    } else {
      return BoxDecoration(
        color: Colors.blue.withOpacity(0.5),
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
                      color:
                          events[i]['type'] == 'concert'
                              ? Colors.red
                              : Colors.blue,
                      shape: BoxShape.circle,
                    ),
                  ),
                if (events.length > 3)
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: Colors.grey,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  /// Показывает детали события
  void _showEventDetails(Map<String, dynamic> event) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(event['title']),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (event['description'] != 'Нет описания')
                Text('Описание: ${event['description']}'),
              const SizedBox(height: 12),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: 'Дата: ',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    TextSpan(
                      text: DateFormat(
                        'EEEE, d MMMM yyyy, HH:mm',
                        'ru_RU',
                      ).format(event['date']),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: 'Место: ',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    TextSpan(text: event['location']),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: 'Тип: ',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    TextSpan(
                      text:
                          event['type'] == 'concert'
                              ? '🎤 Концерт'
                              : '🎼 Репетиция',
                      style: TextStyle(
                        color:
                            event['type'] == 'concert'
                                ? Colors.red
                                : Colors.blue,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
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
                      backgroundColor:
                          event['type'] == 'concert' ? Colors.red : Colors.blue,
                      child: Icon(
                        event['type'] == 'concert'
                            ? Icons.music_note
                            : Icons.mic,
                        size: 18,
                        color: Colors.white,
                      ),
                    ),
                    title: Text(event['title']),
                    subtitle: Text(
                      '${DateFormat('HH:mm').format(event['date'])} · ${event['location']}',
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
          if (_lastUpdated != null)
            Tooltip(
              message:
                  _isUsingCache
                      ? 'Данные могут быть устаревшими\nПоследнее обновление: ${DateFormat('dd.MM.yyyy HH:mm').format(_lastUpdated!)}'
                      : 'Данные актуальны на ${DateFormat('dd.MM.yyyy HH:mm').format(_lastUpdated!)}',
              child: IconButton(
                icon:
                    _isUsingCache
                        ? Icon(
                          Icons.warning_amber_rounded,
                          color: Colors.orange,
                        )
                        : Icon(Icons.update, color: Colors.green),
                onPressed: _refreshData,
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
                            // Адаптивные цвета для светлой/тёмной темы
                            weekdayStyle: TextStyle(
                              color:
                                  Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? Colors
                                          .white70 // Светло-серый для будней в тёмной теме
                                      : Colors
                                          .black87, // Тёмно-серый для будней в светлой теме
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                            weekendStyle: TextStyle(
                              color:
                                  Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? Colors
                                          .redAccent
                                          .shade200 // Ярко-красный для выходных в тёмной теме
                                      : Colors
                                          .red, // Стандартный красный в светлой теме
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
                                        color: Colors.grey[600],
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
                                          color: Colors.grey[500],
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
                                final isToday = isSameDay(
                                  event['date'],
                                  DateTime.now(),
                                );
                                final isFuture = (event['date'] as DateTime)
                                    .isAfter(DateTime.now());

                                return Card(
                                  margin: const EdgeInsets.symmetric(
                                    vertical: 4,
                                  ),
                                  child: ListTile(
                                    leading: CircleAvatar(
                                      backgroundColor:
                                          event['type'] == 'concert'
                                              ? Colors.red
                                              : Colors.blue,
                                      child: Icon(
                                        event['type'] == 'concert'
                                            ? Icons.music_note
                                            : Icons.mic,
                                        size: 20,
                                        color: Colors.white,
                                      ),
                                    ),
                                    title: Row(
                                      children: [
                                        Text(event['title']),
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
                                              color: Colors.green.withOpacity(
                                                0.2,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: const Text(
                                              'СЕГОДНЯ',
                                              style: TextStyle(
                                                fontSize: 10,
                                                color: Colors.green,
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
                                          DateFormat(
                                            'EEEE, d MMMM yyyy, HH:mm',
                                            'ru_RU',
                                          ).format(event['date']),
                                          style: TextStyle(
                                            color:
                                                isFuture ? null : Colors.grey,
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
                                              color: Colors.grey,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              event['location'],
                                              style: TextStyle(
                                                color: Colors.grey[700],
                                                fontSize: 13,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                    trailing: Icon(
                                      Icons.chevron_right,
                                      color: Colors.grey,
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

// Фейковая иконка для репетиции (т.к. нет стандартной)
class RehearsalIcon extends StatelessWidget {
  final double size;
  final Color color;

  const RehearsalIcon({Key? key, this.size = 24, this.color = Colors.black})
    : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Icon(Icons.music_note, size: size, color: color);
  }
}
