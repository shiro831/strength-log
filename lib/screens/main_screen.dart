import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_database.dart';
import '../l10n/strings.dart';
import 'history_screen.dart';
import 'progress_screen.dart';
import 'routines_screen.dart';
import 'settings_screen.dart';
import 'today_screen.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    final t = Strings(context.watch<AppDatabase>().settings.isJa);
    const screens = <Widget>[
      TodayScreen(),
      HistoryScreen(),
      RoutinesScreen(),
      ProgressScreen(),
      SettingsScreen(),
    ];
    return Scaffold(
      body: SafeArea(
        child: IndexedStack(index: _currentIndex, children: screens),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (i) => setState(() => _currentIndex = i),
        elevation: 8,
        height: 65,
        destinations: [
          NavigationDestination(
            key: const Key('tab_today'),
            icon: const Icon(Icons.today_outlined),
            selectedIcon: const Icon(Icons.today),
            label: t.tr('ホーム', 'Today'),
          ),
          NavigationDestination(
            key: const Key('tab_history'),
            icon: const Icon(Icons.history),
            selectedIcon: const Icon(Icons.history),
            label: t.tr('履歴', 'History'),
          ),
          NavigationDestination(
            key: const Key('tab_routines'),
            icon: const Icon(Icons.list_alt_outlined),
            selectedIcon: const Icon(Icons.list_alt),
            label: t.tr('ルーティン', 'Routines'),
          ),
          NavigationDestination(
            key: const Key('tab_progress'),
            icon: const Icon(Icons.show_chart),
            selectedIcon: const Icon(Icons.show_chart),
            label: t.tr('進捗', 'Progress'),
          ),
          NavigationDestination(
            key: const Key('tab_settings'),
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: const Icon(Icons.settings),
            label: t.tr('設定', 'Settings'),
          ),
        ],
      ),
    );
  }
}
