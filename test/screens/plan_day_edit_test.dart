import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_app/data/app_database.dart';
import 'package:flutter_app/data/models/taxonomy.dart';
import 'package:flutter_app/screens/main_screen.dart';
import 'package:flutter_app/session/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:provider/provider.dart';

Future<AppDatabase> openDb(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 4000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  // Hive is deliberately not closed here: closing after the last write hangs
  // the fake-async teardown; the temp dir is per test and the process exits.
  late AppDatabase db;
  await tester.runAsync(() async {
    final dir = await Directory.systemTemp.createTemp('plan_nav');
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

/// Taps a button that closes the sheet and then writes to Hive: the route
/// must finish popping (fake clock) before the write starts, and the write
/// needs real time to complete.
Future<void> tapAndSave(WidgetTester tester, Finder f) async {
  await tester.tap(f);
  await tester.pumpAndSettle();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 100)),
  );
  await tester.pumpAndSettle();
  // flush continuations of the write that were queued in the fake zone
  await tester.pump(const Duration(milliseconds: 50));
}

DateTime today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

void main() {
  testWidgets('tapping a future day edits its plan (add, change, remove)', (
    tester,
  ) async {
    final db = await openDb(tester);
    final t = today();
    final day = DateTime(t.year, t.month, t.day);
    await tester.pumpWidget(app(db, const MainScreen()));
    await tester.pump();
    await tester.tap(find.byKey(const Key('tab_history')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cal_edit_hint')), findsOneWidget);

    // add
    await tester.tap(find.byKey(Key('cal_day_${t.day}')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('plan_day_title')), findsOneWidget);
    expect(find.byKey(const Key('plan_day_remove')), findsNothing);
    final save = find.byKey(const Key('plan_day_save'));
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await tester.tap(find.byKey(const Key('plan_day_g_chest')));
    await tester.tap(find.byKey(const Key('plan_day_g_arms')));
    await tester.pump();
    await tapAndSave(tester, save);
    expect(db.plannedDays().single.date, day);
    expect(db.plannedDays().single.groups, [
      MuscleGroup.chest,
      MuscleGroup.arms,
    ]);

    // change
    await tester.tap(find.byKey(Key('cal_day_${t.day}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plan_day_g_arms')));
    await tester.pump();
    await tapAndSave(tester, find.byKey(const Key('plan_day_save')));
    expect(db.plannedDays().single.groups, [MuscleGroup.chest]);

    // remove
    await tester.tap(find.byKey(Key('cal_day_${t.day}')));
    await tester.pumpAndSettle();
    await tapAndSave(tester, find.byKey(const Key('plan_day_remove')));
    expect(db.plannedDays(), isEmpty);

    // the calendar can be browsed into the next month to plan ahead
    await tester.tap(find.byKey(const Key('cal_next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cal_day_15')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plan_day_g_legs')));
    await tester.pump();
    await tapAndSave(tester, find.byKey(const Key('plan_day_save')));
    final nm = DateTime(t.year, t.month + 1, 15);
    expect(db.plannedDays().single.date, nm);
  });
}
