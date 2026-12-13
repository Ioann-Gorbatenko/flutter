import 'dart:io';
import 'package:flutter/material.dart';
import '../services/concert_reminders.dart';
import 'app_section.dart';
import 'choir_basics_screen.dart';
import 'concert_reminder_settings.dart';
import 'downloads_screen.dart';
import 'help_screen.dart';
import 'music_screen.dart';
import 'piano_route.dart';
import 'schedule_screen.dart';
import 'sheet_music_screen.dart';
import 'package:flutter_application_1/screens/theme_provider.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingsSupportScreen extends StatefulWidget {
  const SettingsSupportScreen({super.key, this.onOpenSection});

  final ValueChanged<AppSection>? onOpenSection;

  @override
  _SettingsSupportScreenState createState() => _SettingsSupportScreenState();
}

class _SettingsSupportScreenState extends State<SettingsSupportScreen> {
  Future<void> _launchUrl(String url) async {
    final hasInternet = await _hasInternetConnection();
    if (!hasInternet) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => NoInternetScreen()),
      );
      return;
    }

    if (await canLaunch(url)) {
      await launch(url);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Не удалось открыть ссылку. Попробуйте ещё раз.'),
        ),
      );
    }
  }

  Future<bool> _hasInternetConnection() async {
    try {
      final result = await InternetAddress.lookup('google.com');
      return result.isNotEmpty && result[0].rawAddress.isNotEmpty;
    } on SocketException {
      return false;
    }
  }

  Future<void> _writeToDirector() async {
    final uri = Uri.https('t.me', '/vanyagorbatenko63');
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (error) {
      debugPrint('Failed to open Telegram: $error');
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Не удалось открыть Telegram. Попробуйте ещё раз.'),
      ),
    );
  }

  void _openHelp() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder:
            (helpContext) => HelpScreen(
              onOpenSection: (topic) {
                if (topic == HelpTopic.piano) {
                  openPiano(helpContext);
                  return;
                }
                final select = widget.onOpenSection;
                if (select != null) {
                  Navigator.of(helpContext).pop();
                  select(switch (topic) {
                    HelpTopic.notes => AppSection.notes,
                    HelpTopic.music => AppSection.music,
                    HelpTopic.schedule => AppSection.schedule,
                    HelpTopic.piano => AppSection.more,
                  });
                  return;
                }
                Navigator.of(helpContext).push<void>(
                  MaterialPageRoute(
                    builder:
                        (_) => switch (topic) {
                          HelpTopic.notes => SheetMusicScreen(),
                          HelpTopic.music => MusicScreen(),
                          HelpTopic.schedule => ScheduleScreen(),
                          HelpTopic.piano =>
                            throw StateError('Handled by openPiano'),
                        },
                  ),
                );
              },
            ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.onOpenSection == null ? 'Настройки и поддержка' : 'Ещё',
        ),
      ),
      body: ListView(
        children: [
          if (widget.onOpenSection != null) ...[
            ListTile(
              leading: const Icon(Icons.piano_outlined),
              title: const Text('Пианино'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openPiano(context),
            ),
            ListTile(
              leading: const Icon(Icons.school_outlined),
              title: const Text('Хор с нуля'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => ChoirBasicsScreen.open(context),
            ),
            const Divider(),
          ],
          SwitchListTile(
            title: Text(
              'Тёмная тема',
              style: TextStyle(
                color: Theme.of(context).textTheme.bodyLarge?.color,
              ),
            ),
            value: themeProvider.currentTheme == AppTheme.dark,
            onChanged: (value) {
              themeProvider.toggleTheme();
            },
          ),
          if (ConcertReminders.supported) const ConcertReminderSettings(),
          ListTile(
            leading: const Icon(Icons.download_done_outlined),
            title: const Text('Скачанные материалы'),
            trailing: const Icon(Icons.chevron_right),
            onTap:
                () => Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => const DownloadsScreen()),
                ),
          ),
          ListTile(
            leading: const Icon(Icons.help_outline),
            title: const Text('Помощь по приложению'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openHelp,
          ),
          ListTile(
            leading: const Icon(Icons.send_outlined),
            title: const Text('Написать руководителю'),
            subtitle: const Text('Откроется Telegram'),
            onTap: _writeToDirector,
          ),
          ListTile(
            title: Text('VK'),
            leading: Icon(Icons.link),
            onTap: () => _launchUrl('https://vk.com/xor_vuc'),
          ),
          ListTile(
            title: Text('Instagram'),
            leading: Icon(Icons.link),
            onTap:
                () => _launchUrl(
                  'https://instagram.com/xor_vuc?igshid=1pdh6hdtgx3jp',
                ),
          ),
          ListTile(
            title: Text('Сайт хора'),
            leading: Icon(Icons.link),
            onTap: () => _launchUrl('https://xor-vuc.tilda.ws/page1'),
          ),
        ],
      ),
    );
  }
}

// === Экран "Нет интернета" ===
class NoInternetScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Нет подключения к интернету')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.wifi_off, size: 64, color: Colors.grey),
              SizedBox(height: 16),
              Text(
                'Для открытия внешних ссылок требуется подключение к интернету.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16),
              ),
              SizedBox(height: 24),
              ElevatedButton(
                onPressed: () => Navigator.pop(context),
                child: Text('Назад'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
