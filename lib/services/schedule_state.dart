import 'dart:async';

import 'package:flutter/widgets.dart';

import 'concert_reminders.dart';
import 'schedule_repository.dart';

class ScheduleState extends ChangeNotifier with WidgetsBindingObserver {
  ScheduleState({
    Future<ScheduleSnapshot?> Function() readCache =
        ScheduleRepository.readCache,
    Future<ScheduleSnapshot> Function() fetch = ScheduleRepository.refresh,
    DateTime Function() clock = DateTime.now,
  }) : _readCache = readCache,
       _fetch = fetch,
       _clock = clock {
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  static const refreshInterval = Duration(minutes: 15);
  final Future<ScheduleSnapshot?> Function() _readCache;
  final Future<ScheduleSnapshot> Function() _fetch;
  final DateTime Function() _clock;
  ScheduleSnapshot? _snapshot;
  Object? _error;
  Future<void>? _pending;
  Timer? _boundary;
  bool _cacheRead = false;
  bool _disposed = false;

  ScheduleSnapshot? get snapshot => _snapshot;
  Object? get error => _error;
  bool get refreshing => _pending != null;
  bool get loading => _snapshot == null && refreshing;
  DateTime get now => _clock();

  Future<void> refresh() {
    return _pending ??= Future<void>.microtask(() async {
      if (_disposed) return;
      notifyListeners();
      if (!_cacheRead) {
        _cacheRead = true;
        final cached = await _readCache();
        if (_disposed) return;
        if (cached != null) {
          _snapshot = cached;
          _updateVisibility();
        }
      }
      try {
        final updated = await _fetch();
        if (_disposed) return;
        _snapshot = updated;
        _error = null;
      } catch (error) {
        if (_disposed) return;
        _error = error;
        final saved = _snapshot;
        if (saved != null) {
          unawaited(
            ConcertReminders.sync(saved.events).catchError((Object error) {
              debugPrint('Could not restore concert reminders: $error');
            }),
          );
        }
      }
    }).whenComplete(() {
      _pending = null;
      if (!_disposed) _updateVisibility();
    });
  }

  void _updateVisibility() {
    _boundary?.cancel();
    final current = now;
    DateTime? next;
    for (final event in _snapshot?.events ?? const <Map<String, dynamic>>[]) {
      final start = scheduleEventStart(event);
      final meeting = scheduleTimeOnDate(
        event['date'] as DateTime,
        event['meetingTime'],
      );
      if (meeting != null &&
          meeting.isAfter(current) &&
          meeting.isBefore(start) &&
          (next == null || meeting.isBefore(next))) {
        next = meeting;
      }
      final boundary =
          start.isAfter(current) ? start : start.add(eventVisibilityDuration);
      if (boundary.isAfter(current) &&
          (next == null || boundary.isBefore(next))) {
        next = boundary;
      }
    }
    if (next != null) {
      final midnight = DateTime(current.year, current.month, current.day + 1);
      final change = midnight.isBefore(next) ? midnight : next;
      _boundary = Timer(change.difference(current), _updateVisibility);
    }
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _updateVisibility();
    final updatedAt = _snapshot?.updatedAt;
    if (updatedAt == null || now.difference(updatedAt) >= refreshInterval) {
      refresh();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _boundary?.cancel();
    super.dispose();
  }
}
