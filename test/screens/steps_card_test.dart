import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_app/data/app_database.dart';
import 'package:flutter_app/l10n/strings.dart';
import 'package:flutter_app/screens/steps_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

Future<AppDatabase> openDb(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 2000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  // Hive stays open (closing after a write hangs the fake-async teardown), so
  // boxes are shared between tests: every test uses its own year instead.
  late AppDatabase db;
  await tester.runAsync(() async {
    final dir = await Directory.systemTemp.createTemp('steps_card');
    Hive.init(dir.path);
    db = await AppDatabase.open();
  });
  return db;
}

Widget host(AppDatabase db, DateTime now, {bool ja = true}) => MaterialApp(
  home: Scaffold(
    body: ListenableBuilder(
      listenable: db,
      builder: (_, _) => SingleChildScrollView(
        child: StepsCard(db: db, t: Strings(ja), now: now),
      ),
    ),
  ),
);

/// Taps a dialog button that closes the dialog and then writes to Hive. The
/// pop animation needs the fake clock first; the write then needs real time.
Future<void> tapAndSave(WidgetTester tester, Finder f) async {
  await tester.tap(f);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('empty: yesterday not entered, no average, goal hint', (
    tester,
  ) async {
    final db = await openDb(tester);
    await tester.pumpWidget(host(db, DateTime(2031, 6, 10, 20)));
    expect(find.byKey(const Key('steps_yesterday')), findsOneWidget);
    expect(find.text('未入力'), findsOneWidget);
    expect(find.byKey(const Key('steps_avg')), findsNothing);
    expect(find.byKey(const Key('steps_today')), findsNothing);
    expect(find.byKey(const Key('steps_no_goal')), findsOneWidget);
  });

  testWidgets('headline is yesterday; today only once entered; streak', (
    tester,
  ) async {
    final db = await openDb(tester);
    await tester.runAsync(() async {
      await db.setStepsGoal(8000);
      await db.setSteps(DateTime(2032, 6, 9), 9000);
      await db.setSteps(DateTime(2032, 6, 8), 8000);
      await db.setSteps(DateTime(2032, 6, 7), 3000);
    });
    await tester.pumpWidget(host(db, DateTime(2032, 6, 10, 20)));
    expect(find.text('9,000'), findsOneWidget);
    expect(find.byKey(const Key('steps_today')), findsNothing);
    expect(find.text('2日連続'), findsOneWidget);
    expect(find.text('7日平均 6,667歩'), findsOneWidget);
    for (var i = 0; i < 7; i++) {
      expect(find.byKey(Key('steps_bar_$i')), findsOneWidget);
    }
    await tester.runAsync(() => db.setSteps(DateTime(2032, 6, 10), 1234));
    await tester.pump();
    expect(find.text('今日 1,234歩'), findsOneWidget);
    // a low partial count for today does not touch the streak
    expect(find.text('2日連続'), findsOneWidget);
  });

  testWidgets('add button opens on yesterday and saves there', (tester) async {
    final db = await openDb(tester);
    await tester.pumpWidget(host(db, DateTime(2033, 6, 10, 20)));
    await tester.tap(find.byKey(const Key('steps_add')));
    await tester.pumpAndSettle();
    expect(find.textContaining('昨日 2033年6月9日'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('steps_input')), '12345');
    await tapAndSave(tester, find.byKey(const Key('steps_save')));
    expect(db.stepsOn(DateTime(2033, 6, 9)), 12345);
    expect(db.stepsOn(DateTime(2033, 6, 10)), isNull);
    expect(find.text('12,345'), findsOneWidget);
  });

  testWidgets('any past day can be reached with the arrows', (tester) async {
    final db = await openDb(tester);
    await tester.pumpWidget(host(db, DateTime(2034, 6, 10, 20)));
    await tester.tap(find.byKey(const Key('steps_add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('steps_day_prev')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('steps_day_prev')));
    await tester.pumpAndSettle();
    expect(find.textContaining('2034年6月7日'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('steps_input')), '4000');
    await tapAndSave(tester, find.byKey(const Key('steps_save')));
    expect(db.stepsOn(DateTime(2034, 6, 7)), 4000);
    expect(db.stepsOn(DateTime(2034, 6, 9)), isNull);
  });

  testWidgets('next arrow stops at today (no future days)', (tester) async {
    final db = await openDb(tester);
    await tester.pumpWidget(host(db, DateTime(2036, 6, 10, 20)));
    await tester.tap(find.byKey(const Key('steps_add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('steps_day_next')));
    await tester.pumpAndSettle();
    expect(find.textContaining('今日 2036年6月10日'), findsOneWidget);
    final next = tester.widget<IconButton>(
      find.byKey(const Key('steps_day_next')),
    );
    expect(next.onPressed, isNull);
  });

  testWidgets('invalid input shows an error and does not save', (tester) async {
    final db = await openDb(tester);
    await tester.pumpWidget(host(db, DateTime(2035, 6, 10, 20)));
    await tester.tap(find.byKey(const Key('steps_add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('steps_save')));
    await tester.pumpAndSettle();
    expect(find.text('歩数を入力してください'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('steps_input')), '999999');
    await tester.tap(find.byKey(const Key('steps_save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('1〜200000'), findsOneWidget);
    expect(db.stepsOn(DateTime(2035, 6, 9)), isNull);
  });

  testWidgets('English labels', (tester) async {
    final db = await openDb(tester);
    await tester.pumpWidget(host(db, DateTime(2037, 6, 10, 20), ja: false));
    expect(find.text('Steps'), findsOneWidget);
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.text('Not entered'), findsOneWidget);
  });
}
