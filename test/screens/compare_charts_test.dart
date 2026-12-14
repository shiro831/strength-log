import 'package:flutter/material.dart';
import 'package:flutter_app/data/models/taxonomy.dart';
import 'package:flutter_app/data/models/workout_session.dart';
import 'package:flutter_app/data/strength_calc.dart';
import 'package:flutter_app/l10n/strings.dart';
import 'package:flutter_app/screens/compare_charts.dart';
import 'package:flutter_test/flutter_test.dart';

SetEntry s(double kg, int reps, DateTime at, {double? rpe}) =>
    SetEntry(weightKg: kg, reps: reps, rpe: rpe, completedAt: at);

Future<void> pump(
  WidgetTester tester, {
  required List<SetEntry> today,
  LastPerformance? last,
  LastPerformance? best,
}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: SetComparisonCharts(
            today: today,
            last: last,
            best: best,
            unit: WeightUnit.kg,
            t: Strings(true),
          ),
        ),
      ),
    ),
  );
}

void main() {
  final d0 = DateTime(2025, 3, 10);
  final d1 = DateTime(2025, 3, 3);
  final d2 = DateTime(2025, 2, 1);

  testWidgets('shows three charts and legend for today / last / best', (
    tester,
  ) async {
    await pump(
      tester,
      today: [s(60, 8, d0, rpe: 8), s(60, 7, d0, rpe: 9)],
      last: LastPerformance(d1, [s(57.5, 8, d1), s(57.5, 8, d1)]),
      best: LastPerformance(d2, [s(65, 6, d2, rpe: 9.5)]),
    );
    expect(find.byKey(const Key('chart_weight')), findsOneWidget);
    expect(find.byKey(const Key('chart_reps')), findsOneWidget);
    expect(find.byKey(const Key('chart_rpe')), findsOneWidget);
    expect(find.text('今回'), findsOneWidget);
    expect(find.text('前回 (3/3)'), findsOneWidget);
    expect(find.text('最高 (2/1)'), findsOneWidget);
    expect(find.byKey(const Key('compare_no_history')), findsNothing);
  });

  testWidgets('last == best is drawn once as a merged legend entry', (
    tester,
  ) async {
    final p = LastPerformance(d1, [s(60, 8, d1)]);
    await pump(tester, today: [s(60, 8, d0)], last: p, best: p);
    expect(find.text('前回・最高 (3/3)'), findsOneWidget);
    expect(find.text('最高 (3/3)'), findsNothing);
    expect(find.text('前回 (3/3)'), findsNothing);
  });

  testWidgets('no history shows a hint, and no RPE shows an empty note', (
    tester,
  ) async {
    await pump(tester, today: [s(60, 8, d0)]);
    expect(find.byKey(const Key('compare_no_history')), findsOneWidget);
    expect(find.text('RPEの記録がありません'), findsOneWidget);
  });

  testWidgets('empty today does not crash', (tester) async {
    await pump(tester, today: const []);
    expect(find.byKey(const Key('chart_weight')), findsOneWidget);
  });
}
