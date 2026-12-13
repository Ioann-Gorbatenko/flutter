import 'package:flutter/material.dart';
import 'screens/main_navigation.dart';
import 'package:provider/provider.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter_application_1/screens/theme_provider.dart';
import 'services/schedule_state.dart';
import 'services/music_library_repository.dart';
import 'services/library_downloads.dart';
import 'services/library_collections.dart';
import 'services/music_playback.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final playback = await MusicPlayback.initialize();
  await initializeDateFormatting();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => ThemeProvider()..loadThemeFromPrefs(),
        ),
        ChangeNotifierProvider.value(value: playback),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);

    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ScheduleState()),
        ChangeNotifierProvider(create: (_) => MusicLibraryRepository()),
        ChangeNotifierProvider(create: (_) => LibraryDownloads()),
        ChangeNotifierProvider(create: (_) => LibraryCollections()),
      ],
      child: MaterialApp(
        title: 'Аккорд',
        theme: themeProvider.themeData,
        home: const MainNavigation(),
      ),
    );
  }
}
