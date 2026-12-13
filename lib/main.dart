import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'theme/app_theme.dart';
import 'services/storage_service.dart';
import 'screens/main_screen.dart';
import 'data/app_database.dart';
import 'data/legacy_migration.dart';

/// New strength-log database (v2). Screens will move onto this in later steps.
late final AppDatabase appDb;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Hive storage (also calls Hive.initFlutter and opens legacy boxes)
  await StorageService.init();

  // Open the v2 store and copy legacy strength data across once. The legacy
  // boxes are only read, never modified.
  appDb = await AppDatabase.open();
  try {
    final result = await migrateLegacyIfNeeded(
      appDb,
      readWorkouts: () => StorageService.getAllWorkouts(),
      readMetrics: () => StorageService.getAllMetrics(),
    );
    if (kDebugMode && result != null) {
      debugPrint(
        'Legacy migration: ${result.sessionsImported} sessions, '
        '${result.nonStrengthSkipped} non-strength skipped',
      );
    }
  } catch (e) {
    // Never block app start on a migration problem; it will retry next launch.
    if (kDebugMode) debugPrint('Legacy migration failed: $e');
  }

  // Initialize default achievements
  await StorageService.initializeAchievements();

  // Initialize or get user profile
  final user = StorageService.getUserProfile();
  if (kDebugMode) {
    debugPrint('User initialized: ${user?.name}');
  }

  runApp(const FitFlowApp());
}

class FitFlowApp extends StatelessWidget {
  const FitFlowApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FitFlow',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const MainScreen(),
    );
  }
}
