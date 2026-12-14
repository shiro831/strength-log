import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_app/data/app_database.dart';
import 'package:flutter_app/data/models/workout_session.dart';
import 'package:flutter_app/screens/history_screen.dart';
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
      sets: [SetEntry(weightKg: 60, reps: 5, completedAt: d)],
    ),
  ],
);

void main() {
  testWidgets('history list follows the month shown in the calendar', (
    tester,
  ) async {
    final now = DateTime.now();
    final prev = DateTime(now.year, now.month - 1, 10, 12);
    final cur = DateTime(now.year, now.month, 1, 0, 5);
    late AppDatabase db;
    late Directory dir;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('hist_month');
      Hive.init(dir.path);
      db = await AppDatabase.open();
      await db.saveSession(ses('cur', cur));
      await db.saveSession(ses('prev', prev));
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<AppDatabase>.value(
        value: db,
        child: const MaterialApp(home: HistoryScreen()),
      ),
    );
    await tester.pump();
    // current month only
    expect(find.byKey(const Key('session_cur')), findsOneWidget);
    expect(find.byKey(const Key('session_prev')), findsNothing);

    await tester.tap(find.byKey(const Key('cal_prev')));
    await tester.pump();
    expect(find.byKey(const Key('session_cur')), findsNothing);
    expect(find.byKey(const Key('session_prev')), findsOneWidget);

    // a month with nothing says so
    await tester.tap(find.byKey(const Key('cal_prev')));
    await tester.pump();
    expect(find.byKey(const Key('session_prev')), findsNothing);
    expect(find.text('この月の記録はありません'), findsOneWidget);

    await tester.runAsync(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });
  });
}
