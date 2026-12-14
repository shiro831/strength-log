import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_app/data/app_database.dart';
import 'package:flutter_app/data/models/workout_session.dart';
import 'package:flutter_app/data/models/exercise_def.dart';
import 'package:flutter_app/l10n/strings.dart';
import 'package:flutter_app/screens/equipment_icon.dart';
import 'package:flutter_app/screens/exercise_form.dart';
import 'package:flutter_app/data/models/taxonomy.dart';
import 'package:flutter_app/screens/exercise_list_screen.dart';
import 'package:flutter_app/screens/history_screen.dart';
import 'package:flutter_app/screens/routines_screen.dart';
import 'package:flutter_app/session/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:provider/provider.dart';

WorkoutSession ses(String id, DateTime d) => WorkoutSession(
  id: id,
  startedAt: d,
  endedAt: d.add(const Duration(minutes: 30)),
  exercises: [
    SessionExercise(
      exerciseId: 'bench_press',
      sets: [
        SetEntry(weightKg: 60, reps: 8, completedAt: d),
        SetEntry(weightKg: 60, reps: 6, completedAt: d),
      ],
    ),
    SessionExercise(
      exerciseId: 'db_fly',
      sets: [SetEntry(weightKg: 12, reps: 12, completedAt: d)],
    ),
  ],
);

Future<AppDatabase> openDb(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 4000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  addTearDown(() => tester.runAsync(Hive.close));
  late AppDatabase db;
  await tester.runAsync(() async {
    final dir = await Directory.systemTemp.createTemp('routine_creation');
    Hive.init(dir.path);
    db = await AppDatabase.open();
  });
  return db;
}

Widget app(AppDatabase db, Widget home) => MultiProvider(
  providers: [
    ChangeNotifierProvider<AppDatabase>.value(value: db),
    ChangeNotifierProvider<SessionController>(
      create: (_) => SessionController(db),
    ),
  ],
  child: MaterialApp(home: home),
);

void main() {
  testWidgets('suggested routines can be added from the routines screen', (
    tester,
  ) async {
    final db = await openDb(tester);
    await tester.pumpWidget(app(db, const RoutinesScreen()));
    await tester.pump();
    expect(find.byKey(const Key('routines_empty')), findsOneWidget);

    await tester.tap(find.byKey(const Key('open_presets')));
    await tester.pumpAndSettle();
    for (final id in ['chest', 'shoulders', 'legs', 'core', 'arms']) {
      expect(find.byKey(Key('preset_preset_$id')), findsOneWidget);
    }
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('add_preset_chest')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    final routines = db.allRoutines();
    expect(routines.length, 1);
    expect(routines.first.name.isNotEmpty, isTrue);
    expect(routines.first.items.first.exerciseId, 'bench_press');
  });

  testWidgets('a routine can be built from a past day and saved', (
    tester,
  ) async {
    final db = await openDb(tester);
    await tester.runAsync(
      () => db.saveSession(ses('s1', DateTime(2025, 12, 1, 18))),
    );
    await tester.pumpWidget(app(db, const RoutinesScreen()));
    await tester.pump();
    await tester.tap(find.byKey(const Key('open_from_day')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('from_day_s1')));
    await tester.pumpAndSettle();

    // editor opens prefilled
    expect(find.byKey(const Key('routine_name')), findsOneWidget);
    expect(find.byKey(const Key('sets_value_0')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('sets_value_0'))).data,
      '2',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('rmin_value_0'))).data,
      '6',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('rmax_value_0'))).data,
      '8',
    );
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('save_routine')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    final r = db.allRoutines();
    expect(r.length, 1);
    expect(r.first.items.map((i) => i.exerciseId), ['bench_press', 'db_fly']);
  });

  testWidgets('session detail has a make-routine button', (tester) async {
    final db = await openDb(tester);
    await tester.runAsync(
      () => db.saveSession(ses('s1', DateTime(2025, 12, 1, 18))),
    );
    await tester.pumpWidget(
      app(db, const SessionDetailScreen(sessionId: 's1')),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('session_to_routine')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('routine_name')), findsOneWidget);
    expect(find.byKey(const Key('sets_value_1')), findsOneWidget);
  });

  testWidgets('exercise form returns a custom exercise', (tester) async {
    ExerciseDef? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => TextButton(
            key: const Key('open_form'),
            onPressed: () async =>
                result = await showExerciseForm(ctx, t: Strings(true)),
            child: const Text('x'),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open_form')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('custom_name_ja')), 'テスト種目');
    await tester.tap(find.byKey(const Key('form_equip_dumbbell')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('custom_save')));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.nameJa, 'テスト種目');
    expect(result!.equipment, Equipment.dumbbell);
    expect(result!.isCustom, isTrue);
    expect(result!.id.startsWith('custom_'), isTrue);
  });

  testWidgets('exercise form saves secondary muscles', (tester) async {
    ExerciseDef? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => TextButton(
            key: const Key('open_form'),
            onPressed: () async =>
                result = await showExerciseForm(ctx, t: Strings(true)),
            child: const Text('x'),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open_form')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('custom_name_ja')), 'ディップ風');
    // primary defaults to chest -> chest has no secondary chip
    expect(find.byKey(const Key('form_sec_chest')), findsNothing);
    for (final id in ['triceps', 'shoulders']) {
      final f = find.byKey(Key('form_sec_$id'));
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const Key('custom_save')));
    await tester.pumpAndSettle();
    expect(result!.primary, Muscle.chest);
    // stored in taxonomy order, no duplicates
    expect(result!.secondary, [Muscle.shoulders, Muscle.triceps]);
  });

  testWidgets('changing the main muscle drops it from the secondary set', (
    tester,
  ) async {
    ExerciseDef? result;
    const initial = ExerciseDef(
      id: 'custom_y',
      nameJa: 'Y',
      nameEn: 'Y',
      primary: Muscle.chest,
      secondary: [Muscle.triceps],
      equipment: Equipment.barbell,
      isCustom: true,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => TextButton(
            key: const Key('open_form'),
            onPressed: () async => result = await showExerciseForm(
              ctx,
              t: Strings(true),
              initial: initial,
            ),
            child: const Text('x'),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open_form')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('form_muscle')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('上腕三頭筋').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('form_sec_triceps')), findsNothing);
    await tester.tap(find.byKey(const Key('custom_save')));
    await tester.pumpAndSettle();
    expect(result!.primary, Muscle.triceps);
    expect(result!.secondary, isEmpty);
  });

  testWidgets('exercise list shows icons and filters custom exercises', (
    tester,
  ) async {
    final db = await openDb(tester);
    await tester.runAsync(
      () => db.saveCustomExercise(
        const ExerciseDef(
          id: 'custom_x',
          nameJa: 'テスト種目',
          nameEn: 'Test move',
          primary: Muscle.chest,
          equipment: Equipment.dumbbell,
          isCustom: true,
        ),
      ),
    );
    await tester.pumpWidget(app(db, const ExerciseListScreen()));
    await tester.pump();
    expect(find.byKey(const Key('exrow_bench_press')), findsOneWidget);
    expect(find.byKey(const Key('equip_icon_barbell')), findsWidgets);
    expect(find.byKey(const Key('exrow_custom_x')), findsOneWidget);

    await tester.tap(find.byKey(const Key('eq_custom')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('exrow_custom_x')), findsOneWidget);
    expect(find.byKey(const Key('exrow_bench_press')), findsNothing);
  });

  testWidgets('every equipment has an icon tile', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Wrap(
          children: [for (final e in Equipment.values) EquipmentIcon(e)],
        ),
      ),
    );
    for (final e in Equipment.values) {
      expect(find.byKey(Key('equip_icon_${e.id}')), findsOneWidget);
    }
  });
}
