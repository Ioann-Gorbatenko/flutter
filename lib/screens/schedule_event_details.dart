import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/schedule_repository.dart';

Future<void> showScheduleEventDetails(
  BuildContext context,
  Map<String, dynamic> event,
) {
  final date = event['date'] as DateTime;
  final meetingTime = scheduleTimeOnDate(date, event['meetingTime']);
  final startTime = scheduleTimeOnDate(date, event['eventTime']);
  final meetingLocation = scheduleAddress(event['meetingLocation']);
  final eventLocation = scheduleAddress(event['eventLocation']);
  final separateMeeting =
      meetingLocation != null && meetingLocation != eventLocation;
  final description = event['description']?.toString().trim() ?? '';
  return showDialog<void>(
    context: context,
    builder:
        (context) => AlertDialog(
          scrollable: true,
          title: Text(event['title'] as String),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                DateFormat(
                  'EEEE, d MMMM yyyy',
                  'ru_RU',
                ).format(event['date'] as DateTime),
              ),
              if (description.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(description),
              ],
              if (meetingTime != null || separateMeeting) ...[
                const SizedBox(height: 12),
                Text(
                  meetingTime != null
                      ? 'Сбор в ${DateFormat.Hm().format(meetingTime)}'
                      : 'Место сбора',
                ),
                if (separateMeeting) ScheduleAddressLink(meetingLocation),
              ],
              if (startTime != null || eventLocation != null) ...[
                const SizedBox(height: 12),
                if (startTime != null)
                  Text('Начало в ${DateFormat.Hm().format(startTime)}'),
                ScheduleAddressLink(eventLocation),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Закрыть'),
            ),
          ],
        ),
  );
}

class ScheduleAddressLink extends StatelessWidget {
  const ScheduleAddressLink(this.address, {super.key, this.label, this.color});

  final String? address;
  final String? label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final location = scheduleAddress(address);
    if (location == null) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final color = this.color ?? theme.colorScheme.primary;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _openMap(context, location),
        child: Semantics(
          hint: 'Открыть на карте',
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.place_outlined, size: 18, color: color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label ?? location,
                      style: theme.textTheme.bodyMedium?.copyWith(color: color),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.arrow_outward, size: 15, color: color),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openMap(BuildContext context, String location) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final geo = Uri.parse('geo:0,0?q=${Uri.encodeComponent(location)}');
        if (await launchUrl(geo, mode: LaunchMode.externalApplication)) return;
      } catch (_) {
        // Continue with the web map when the device has no map handler.
      }
    }
    try {
      final web = Uri.https('yandex.ru', '/maps/', {'text': location});
      if (await launchUrl(web, mode: LaunchMode.externalApplication)) return;
    } catch (error) {
      debugPrint('Could not open map: $error');
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Не удалось открыть карту.')));
  }
}
