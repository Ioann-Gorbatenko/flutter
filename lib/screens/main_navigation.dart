import 'package:flutter/material.dart';

import 'app_section.dart';
import 'home_screen.dart';
import 'music_player_controls.dart';
import 'music_screen.dart';
import 'schedule_screen.dart';
import 'settings_support_screen.dart';
import 'sheet_music_screen.dart';

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  AppSection _selected = AppSection.home;
  final _opened = {AppSection.home};
  final _scroll = {
    for (final section in AppSection.values) section: ScrollController(),
  };

  void _select(AppSection section) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (section == _selected) {
      final controller = _scroll[section]!;
      if (controller.hasClients) {
        controller.animateTo(
          0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
      return;
    }
    setState(() {
      _opened.add(section);
      _selected = section;
    });
  }

  @override
  void dispose() {
    for (final controller in _scroll.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Widget _page(AppSection section) => switch (section) {
    AppSection.home => HomeScreen(onOpenSection: _select),
    AppSection.schedule => ScheduleScreen(),
    AppSection.notes => SheetMusicScreen(),
    AppSection.music => MusicScreen(),
    AppSection.more => SettingsSupportScreen(onOpenSection: _select),
  };

  @override
  Widget build(BuildContext context) => PopScope<void>(
    canPop: _selected == AppSection.home,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && _selected != AppSection.home) _select(AppSection.home);
    },
    child: Scaffold(
      body: IndexedStack(
        index: _selected.index,
        children: [
          for (final section in AppSection.values)
            if (_opened.contains(section))
              TickerMode(
                enabled: _selected == section,
                child: PrimaryScrollController(
                  controller: _scroll[section]!,
                  automaticallyInheritForPlatforms:
                      TargetPlatform.values.toSet(),
                  child: _page(section),
                ),
              )
            else
              const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SafeArea(top: false, bottom: false, child: MusicMiniPlayer()),
          NavigationBar(
            selectedIndex: _selected.index,
            onDestinationSelected: (index) => _select(AppSection.values[index]),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home),
                label: 'Главная',
              ),
              NavigationDestination(
                icon: Icon(Icons.calendar_month_outlined),
                selectedIcon: Icon(Icons.calendar_month),
                label: 'Расписание',
              ),
              NavigationDestination(
                icon: Icon(Icons.menu_book_outlined),
                selectedIcon: Icon(Icons.menu_book),
                label: 'Ноты',
              ),
              NavigationDestination(
                icon: Icon(Icons.library_music_outlined),
                selectedIcon: Icon(Icons.library_music),
                label: 'Музыка',
              ),
              NavigationDestination(
                icon: Icon(Icons.grid_view_outlined),
                label: 'Ещё',
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
