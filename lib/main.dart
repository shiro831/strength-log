import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import 'theme/app_theme.dart';
import 'services/storage_service.dart';
import 'screens/main_screen.dart';
import 'data/app_database.dart';
import 'data/legacy_migration.dart';
import 'session/session_controller.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Hive storage (also calls Hive.initFlutter and opens legacy boxes)
  await StorageService.init();

  // Open the v2 store and copy legacy strength data across once. The legacy
  // boxes are only read, never modified.
  final appDb = await AppDatabase.open();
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

  runApp(FitFlowApp(db: appDb));
}

class FitFlowApp extends StatelessWidget {
  const FitFlowApp({super.key, required this.db});

  final AppDatabase db;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AppDatabase>.value(value: db),
        ChangeNotifierProvider<SessionController>(
          create: (_) => SessionController(db),
        ),
      ],
      child: MaterialApp(
        title: 'WinMyDay: Workout & Food Log',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        // Pin the locale to Japanese. The bundled Noto Sans CJK JP has `locl`
        // glyph variants; without this an iPhone set to Chinese makes Flutter
        // pick the zh forms and the Japanese kanji are drawn Chinese-style.
        locale: const Locale('ja'),
        supportedLocales: const [Locale('ja'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const MainScreen(),
      ),
    );
  }
}
