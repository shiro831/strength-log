import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_app/data/app_database.dart';
import 'package:flutter_app/data/models/plan.dart';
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
  testWidgets('long-press drag moves a planned day; occupied day swaps', (
    tester,
  ) async {
    final db = await openDb(tester);
    final t = today();
    final m = DateTime(t.year, t.month + 1, 1);
    await tester.runAsync(
      () => db.savePlannedDays([
        PlannedDay(DateTime(m.year, m.month, 10), const [MuscleGroup.chest]),
        PlannedDay(DateTime(m.year, m.month, 12), const [MuscleGroup.legs]),
      ]),
    );
    await tester.pumpWidget(app(db, const MainScreen()));
    await tester.pump();
    await tester.tap(find.byKey(const Key('tab_history')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cal_next')));
    await tester.pumpAndSettle();

    Future<void> drag(int from, int to) async {
      final start = tester.getCenter(find.byKey(Key('cal_day_$from')));
      final end = tester.getCenter(find.byKey(Key('cal_day_$to')));
      final g = await tester.startGesture(start);
      await tester.pump(const Duration(milliseconds: 400)); // long press
      await g.moveTo(end);
      await tester.pump();
      await g.up(); // fake zone: the snackbar timer must live there too
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 50));
    }

    // chest 10 -> empty 20
    await drag(10, 20);
    expect(db.plannedDays().map((d) => d.date.day), [12, 20]);
    expect(db.plannedDays().firstWhere((d) => d.date.day == 20).groups, [
      MuscleGroup.chest,
    ]);
    expect(find.byKey(const Key('cal_plan_20')), findsOneWidget);

    // chest 20 -> occupied 12 swaps
    await drag(20, 12);
    final byDay = {for (final d in db.plannedDays()) d.date.day: d.groups};
    expect(byDay[12], [MuscleGroup.chest]);
    expect(byDay[20], [MuscleGroup.legs]);
    // let the 'moved' snackbar time out while the tree is still mounted
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });
}
