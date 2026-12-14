import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_app/data/app_database.dart';
import 'package:flutter_app/data/models/app_settings.dart';
import 'package:flutter_app/data/models/taxonomy.dart';
import 'package:flutter_app/screens/active_session_screen.dart';
import 'package:flutter_app/session/session_controller.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:provider/provider.dart';

void main() {
  late Directory dir;
  late AppDatabase db;
  late SessionController c;
  late DateTime clock;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('active_screen_test');
    Hive.init(dir.path);
    db = await AppDatabase.open();
    clock = DateTime(2025, 3, 3, 18);
    c = SessionController(db, clock: () => clock);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Widget app() => MultiProvider(
    providers: [
      ChangeNotifierProvider<AppDatabase>.value(value: db),
      ChangeNotifierProvider<SessionController>.value(value: c),
    ],
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      home: const ActiveSessionScreen(),
    ),
  );

  /// Hive does real file IO, which only completes in the real async zone.
  /// Call this before asserting on the database.
  Future<void> io(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }

  /// The screen has a 1s periodic ticker, so pumpAndSettle() would never
  /// return. Advance a fixed number of frames instead.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app());
    await settle(tester);
  }

  Text textOf(WidgetTester tester, String key) =>
      tester.widget<Text>(find.byKey(Key(key)));

  testWidgets('full flow: add exercise, log set, rest bar, finish', (
    tester,
  ) async {
    await tester.runAsync(() => c.start());
    await pumpApp(tester);

    // add an exercise through the picker, searching in Japanese
    await tester.tap(find.byKey(const Key('add_exercise')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('exercise_search')), 'ベンチ');
    await settle(tester);
    expect(find.byKey(const Key('pick_bench_press')), findsOneWidget);
    expect(find.byKey(const Key('pick_squat')), findsNothing);
    await tester.tap(find.byKey(const Key('pick_bench_press')));
    await settle(tester);
    expect(find.text('ベンチプレス'), findsOneWidget);
    expect(find.text('前回の記録なし'), findsOneWidget);
    expect(find.byKey(const Key('rest_clock')), findsNothing);

    // weight 0 -> 5 (two +2.5 taps), reps 8 -> 9, then log
    final plus = find.byKey(const Key('w_0_plus'));
    await tester.ensureVisible(plus);
    await tester.tap(plus);
    await tester.tap(plus);
    await tester.tap(find.byKey(const Key('r_0_plus')));
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const Key('w_0_value')),
        matching: find.text('5'),
      ),
      findsOneWidget,
    );
    final log = find.byKey(const Key('log_set_0'));
    await tester.ensureVisible(log);
    await tester.tap(log);
    await settle(tester);

    expect(find.text('5 kg × 9'), findsOneWidget);
    expect(textOf(tester, 'rest_clock').data, '2:00'); // bench library rest

    await tester.tap(find.byKey(const Key('rest_plus')));
    await tester.pump();
    expect(textOf(tester, 'rest_clock').data, '2:15');
    await tester.tap(find.byKey(const Key('rest_skip')));
    await tester.pump();
    expect(find.byKey(const Key('rest_clock')), findsNothing);

    // the next row pre-fills with what was just done
    expect(
      find.descendant(
        of: find.byKey(const Key('r_0_value')),
        matching: find.text('9'),
      ),
      findsOneWidget,
    );

    await io(tester);
    expect(db.activeSession()!.exercises.single.sets.length, 1);

    await tester.tap(find.byKey(const Key('finish_button')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('confirm_finish')));
    await settle(tester);
    await io(tester);
    expect(db.activeSession(), isNull);
    expect(db.finishedSessions().length, 1);
  });

  testWidgets('rest clock counts down and then shows overtime', (tester) async {
    await tester.runAsync(() async {
      await c.start();
      await c.addExercise('bench_press');
      await c.logSet(0, weightKg: 60, reps: 10);
    });
    await pumpApp(tester);

    expect(textOf(tester, 'rest_clock').data, '2:00');
    clock = clock.add(const Duration(seconds: 65));
    await tester.pump(const Duration(seconds: 1));
    expect(textOf(tester, 'rest_clock').data, '0:55');
    clock = clock.add(const Duration(seconds: 70));
    await tester.pump(const Duration(seconds: 1));
    expect(textOf(tester, 'rest_clock').data, '+0:15');
    expect(find.text('レスト終了'), findsOneWidget);
  });

  testWidgets('weight is shown in lb when that unit is selected', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await db.saveSettings(const AppSettings(unit: WeightUnit.lb));
      await c.start();
      await c.addExercise('bench_press');
      await c.logSet(0, weightKg: 45.359237, reps: 5); // exactly 100 lb
    });
    await pumpApp(tester);
    expect(find.text('100 lb × 5'), findsOneWidget);
  });

  testWidgets('English UI when language is en', (tester) async {
    await tester.runAsync(() async {
      await db.saveSettings(const AppSettings(language: 'en'));
      await c.start();
    });
    await pumpApp(tester);
    expect(find.text('Add exercise'), findsOneWidget);
    expect(find.text('Finish'), findsOneWidget);
  });

  testWidgets('deleting a logged set removes it', (tester) async {
    await tester.runAsync(() async {
      await c.start();
      await c.addExercise('squat');
      await c.logSet(0, weightKg: 100, reps: 5);
    });
    await pumpApp(tester);
    expect(find.byKey(const Key('set_0_0')), findsOneWidget);
    final del = find.byKey(const Key('del_set_0_0'));
    await tester.ensureVisible(del);
    await tester.tap(del);
    await settle(tester);
    expect(find.byKey(const Key('set_0_0')), findsNothing);
    await io(tester);
    expect(db.activeSession()!.exercises.single.sets, isEmpty);
  });

  testWidgets('custom exercise can be created from the picker', (tester) async {
    await tester.runAsync(() => c.start());
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('add_exercise')));
    await settle(tester);
    await tester.tap(find.text('カスタム種目を作成'));
    await settle(tester);

    // saving without a name is rejected
    await tester.tap(find.byKey(const Key('custom_save')));
    await tester.pump();
    expect(find.text('名前を入力してください'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('custom_name_ja')), 'ケーブルプレス');
    await tester.tap(find.byKey(const Key('custom_save')));
    await io(tester); // custom exercise is written, then the picker closes
    await settle(tester);
    await io(tester);
    expect(find.text('ケーブルプレス'), findsOneWidget);
    expect(
      c.session!.exercises.single.exerciseId.startsWith('custom_'),
      isTrue,
    );
  });
}
