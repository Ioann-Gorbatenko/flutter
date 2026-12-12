import 'package:flutter/material.dart';

import '../services/concert_reminders.dart';
import '../services/schedule_repository.dart';

class ConcertReminderSettings extends StatefulWidget {
  const ConcertReminderSettings({super.key});

  @override
  State<ConcertReminderSettings> createState() =>
      _ConcertReminderSettingsState();
}

class _ConcertReminderSettingsState extends State<ConcertReminderSettings>
    with WidgetsBindingObserver {
  bool _enabled = false;
  bool _busy = true;
  bool _exact = true;
  ConcertReminderTime _time = ConcertReminderTime.oneDay;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_busy) _load();
  }

  Future<void> _load() async {
    try {
      final settings = await ConcertReminders.preferences();
      final exact =
          await ConcertReminders.channel.invokeMethod<bool>(
            'canScheduleExactly',
          ) ??
          false;
      if (!mounted) return;
      setState(() {
        _enabled = settings.enabled;
        _time = settings.time;
        _exact = exact;
      });
    } catch (error) {
      debugPrint('Reminder settings failed: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _save(bool enabled, ConcertReminderTime time) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (enabled && !_enabled) {
        final allowed =
            await ConcertReminders.channel.invokeMethod<bool>(
              'requestPermission',
            ) ??
            false;
        if (!allowed) {
          if (mounted)
            _message(
              'Разрешите уведомления для «Аккорда» в настройках телефона.',
            );
          return;
        }
      }
      await ConcertReminders.save(enabled, time);
      if (mounted)
        setState(() {
          _enabled = enabled;
          _time = time;
        });
      final cached = await ScheduleRepository.readCache();
      await ConcertReminders.sync(cached?.events ?? []);
    } catch (error) {
      debugPrint('Could not set concert reminders: $error');
      if (mounted)
        _message('Не удалось запланировать напоминания. Попробуйте ещё раз.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openExactSettings() async {
    try {
      await ConcertReminders.channel.invokeMethod<void>('openExactSettings');
    } catch (error) {
      if (mounted) _message('Не удалось открыть настройки точного времени.');
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SwitchListTile(
        secondary: const Icon(Icons.notifications_outlined),
        title: const Text('Напоминать о концертах'),
        value: _enabled,
        onChanged: _busy ? null : (enabled) => _save(enabled, _time),
      ),
      if (_enabled) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: DropdownButtonFormField<ConcertReminderTime>(
            value: _time,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Когда напоминать'),
            items: [
              for (final time in ConcertReminderTime.values)
                DropdownMenuItem(value: time, child: Text(time.label)),
            ],
            onChanged:
                _busy
                    ? null
                    : (time) {
                      if (time != null) _save(true, time);
                    },
          ),
        ),
        if (!_exact)
          ListTile(
            title: const Text('Разрешить точное время'),
            subtitle: const Text(
              'Без этого разрешения Android может задержать уведомление.',
            ),
            trailing: const Icon(Icons.open_in_new),
            onTap: _openExactSettings,
          ),
      ],
    ],
  );
}
