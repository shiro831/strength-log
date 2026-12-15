import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_database.dart';
import '../l10n/strings.dart';
import 'history_screen.dart';
import 'meals_screen.dart';
import 'plan_screen.dart';
import 'routines_screen.dart';
import 'settings_screen.dart';
import 'tab_request.dart';
import 'today_screen.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    mainShellMounted = true;
    mainTabRequest.addListener(_onRequest);
  }

  @override
  void dispose() {
    mainShellMounted = false;
    mainTabRequest.removeListener(_onRequest);
    super.dispose();
  }

  void _onRequest() {
    final i = mainTabRequest.value;
    if (i == null) return;
    mainTabRequest.value = null;
    if (mounted) setState(() => _currentIndex = i);
  }

  @override
  Widget build(BuildContext context) {
    final t = Strings(context.watch<AppDatabase>().settings.isJa);
    const screens = <Widget>[
      TodayScreen(),
      RoutinesScreen(),
      HistoryScreen(),
      MealsScreen(),
      PlanScreen(),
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
            key: const Key('tab_workout'),
            icon: const Icon(Icons.fitness_center_outlined),
            selectedIcon: const Icon(Icons.fitness_center),
            label: t.tr('ワークアウト', 'Workout'),
          ),
          NavigationDestination(
            key: const Key('tab_history'),
            icon: const Icon(Icons.calendar_month_outlined),
            selectedIcon: const Icon(Icons.calendar_month),
            label: t.tr('カレンダー', 'Calendar'),
          ),
          NavigationDestination(
            key: const Key('tab_meals'),
            icon: const Icon(Icons.restaurant_outlined),
            selectedIcon: const Icon(Icons.restaurant),
            label: t.tr('食事', 'Meals'),
          ),
          NavigationDestination(
            key: const Key('tab_plan'),
            icon: const Icon(Icons.event_note_outlined),
            selectedIcon: const Icon(Icons.event_note),
            label: t.tr('プラン', 'Plan'),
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
