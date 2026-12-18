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
  testWidgets('empty: shows "not entered" and no average', (tester) async {
    final db = await openDb(tester);
    await tester.pumpWidget(host(db, DateTime(2031, 6, 10, 20)));
    expect(find.text('未入力'), findsOneWidget);
    expect(find.byKey(const Key('steps_avg')), findsNothing);
  });

  testWidgets('shows today, a 7-day average and 7 bars', (tester) async {
    final db = await openDb(tester);
    await tester.runAsync(() async {
      await db.setSteps(DateTime(2032, 6, 10), 9000);
      await db.setSteps(DateTime(2032, 6, 9), 6000);
      await db.setSteps(DateTime(2032, 6, 1), 99999); // outside the window
    });
    await tester.pumpWidget(host(db, DateTime(2032, 6, 10, 20)));
    expect(find.text('9,000'), findsOneWidget);
    expect(find.text('7日平均 7,500歩'), findsOneWidget);
    for (var i = 0; i < 7; i++) {
      expect(find.byKey(Key('steps_bar_$i')), findsOneWidget);
    }
  });

  testWidgets('tap -> enter -> save updates the card and the database', (
    tester,
  ) async {
    final db = await openDb(tester);
    await tester.pumpWidget(host(db, DateTime(2033, 6, 10, 20)));
    await tester.tap(find.byKey(const Key('steps_card')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('steps_input')), '12345');
    await tapAndSave(tester, find.byKey(const Key('steps_save')));
    expect(db.stepsOn(DateTime(2033, 6, 10)), 12345);
    expect(find.text('12,345'), findsOneWidget);
  });

  testWidgets('yesterday toggle saves to the previous day', (tester) async {
    final db = await openDb(tester);
    await tester.pumpWidget(host(db, DateTime(2034, 6, 10, 20)));
    await tester.tap(find.byKey(const Key('steps_card')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('昨日'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('steps_input')), '4000');
    await tapAndSave(tester, find.byKey(const Key('steps_save')));
    expect(db.stepsOn(DateTime(2034, 6, 9)), 4000);
    expect(db.stepsOn(DateTime(2034, 6, 10)), isNull);
  });

  testWidgets('invalid input shows an error and does not save', (tester) async {
    final db = await openDb(tester);
    await tester.pumpWidget(host(db, DateTime(2035, 6, 10, 20)));
    await tester.tap(find.byKey(const Key('steps_card')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('steps_save')));
    await tester.pumpAndSettle();
    expect(find.text('歩数を入力してください'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('steps_input')), '999999');
    await tester.tap(find.byKey(const Key('steps_save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('1〜200000'), findsOneWidget);
    expect(db.stepsOn(DateTime(2035, 6, 10)), isNull);
  });

  testWidgets('English labels', (tester) async {
    final db = await openDb(tester);
    await tester.pumpWidget(host(db, DateTime(2037, 6, 10, 20), ja: false));
    expect(find.text("Today's steps"), findsOneWidget);
    expect(find.text('Not entered'), findsOneWidget);
  });
}
