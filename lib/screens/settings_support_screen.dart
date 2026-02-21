import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_application_1/screens/support_chat_screen.dart';
import 'package:flutter_application_1/screens/theme_provider.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingsSupportScreen extends StatefulWidget {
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Не удалось открыть URL: $url')));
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

  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    return Scaffold(
      appBar: AppBar(title: Text('Настройки и поддержка')),
      body: ListView(
        children: [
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
          // ListTile(
          //   title: Text(
          //     'О приложении',
          //     style: TextStyle(
          //       color: Theme.of(context).textTheme.bodyLarge?.color,
          //     ),
          //   ),
          //   onTap: () {
          //     // Логика для страницы "О приложении"
          //   },
          //   trailing: Icon(
          //     Icons.info,
          //     color: Theme.of(context).iconTheme.color,
          //   ),
          // ),
          ListTile(
            title: Text('Чат с поддержкой'),
            trailing: Icon(Icons.chat),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => SupportChatScreen()),
              );
            },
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
