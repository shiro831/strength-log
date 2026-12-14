import 'package:flutter/material.dart';
import 'package:flutter_app/data/models/taxonomy.dart';
import 'package:flutter_app/data/models/workout_session.dart';
import 'package:flutter_app/data/strength_calc.dart';
import 'package:flutter_app/l10n/strings.dart';
import 'package:flutter_app/screens/compare_charts.dart';
import 'package:flutter_app/screens/one_rm_badge.dart';
import 'package:flutter_test/flutter_test.dart';

SetEntry s(double kg, int reps, DateTime at, {double? rpe}) =>
    SetEntry(weightKg: kg, reps: reps, rpe: rpe, completedAt: at);

Future<void> pump(Tester tester, Widget child) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
}

typedef Tester = WidgetTester;

Widget charts({
  required List<SetEntry> today,
  LastPerformance? last,
  LastPerformance? best,
}) => SetComparisonCharts(
  today: today,
  last: last,
  best: best,
  unit: WeightUnit.kg,
  t: Strings(true),
);

void main() {
  final d0 = DateTime(2025, 3, 10);
  final d1 = DateTime(2025, 3, 3);
  final d2 = DateTime(2025, 2, 1);

  group('combined chart', () {
    testWidgets('one chart holds weight, reps and RPE for all sessions', (
      tester,
    ) async {
      await pump(
        tester,
        charts(
          today: [s(60, 8, d0, rpe: 8), s(60, 7, d0, rpe: 9)],
          last: LastPerformance(d1, [s(57.5, 8, d1), s(57.5, 8, d1)]),
          best: LastPerformance(d2, [s(65, 6, d2, rpe: 9.5)]),
        ),
      );
      expect(find.byKey(const Key('chart_combined')), findsOneWidget);
      // the old per-metric charts are gone
      expect(find.byKey(const Key('chart_weight')), findsNothing);
      expect(find.byKey(const Key('chart_reps')), findsNothing);
      expect(find.byKey(const Key('chart_rpe')), findsNothing);
      for (final k in ['weight', 'oneRm', 'reps', 'today', 'last', 'best']) {
        expect(find.byKey(Key('toggle_$k')), findsOneWidget, reason: k);
      }
      expect(find.text('前回 (3/3)'), findsOneWidget);
      expect(find.text('最高 (2/1)'), findsOneWidget);
    });

    testWidgets('last == best is merged into a single toggle', (tester) async {
      final p = LastPerformance(d1, [s(60, 8, d1)]);
      await pump(tester, charts(today: [s(60, 8, d0)], last: p, best: p));
      expect(find.text('前回・最高 (3/3)'), findsOneWidget);
      expect(find.byKey(const Key('toggle_best')), findsNothing);
    });

    testWidgets('toggles switch off, but never the last one', (tester) async {
      await pump(
        tester,
        charts(
          today: [s(60, 8, d0, rpe: 8)],
          last: LastPerformance(d1, [s(57.5, 8, d1)]),
        ),
      );
      FilterChip chip(String k) =>
          tester.widget<FilterChip>(find.byKey(Key('toggle_$k')));
      expect(chip('oneRm').selected, isTrue);
      await tester.tap(find.byKey(const Key('toggle_oneRm')));
      await tester.pump();
      expect(chip('oneRm').selected, isFalse);
      await tester.tap(find.byKey(const Key('toggle_reps')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('toggle_weight')));
      await tester.pump();
      // weight is the last metric left: it must stay on
      expect(chip('weight').selected, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('no history / no RPE / empty today do not crash', (
      tester,
    ) async {
      await pump(tester, charts(today: [s(60, 8, d0)]));
      expect(find.byKey(const Key('compare_no_history')), findsOneWidget);
      await pump(tester, charts(today: const []));
      expect(find.byKey(const Key('chart_combined')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('1RM badge', () {
    final t = Strings(true);
    Widget badge(OneRepMax rm, {double? pending}) =>
        OneRepMaxBadge(rm: rm, unit: WeightUnit.kg, t: t, pendingKg: pending);

    testWidgets('shows the best single', (tester) async {
      await pump(tester, badge(const OneRepMax(actualKg: 100)));
      expect(find.text('100 kg'), findsOneWidget);
      expect(find.text('更新!'), findsNothing);
    });

    testWidgets('no single yet: shows the computed estimate as the 1RM', (
      tester,
    ) async {
      await pump(tester, badge(const OneRepMax(estimatedKg: 80)));
      expect(find.text('約80 kg'), findsOneWidget);
      expect(find.textContaining('推定値'), findsOneWidget);
      expect(find.text('記録なし'), findsNothing);
    });

    testWidgets('pending 1-rep entry that beats the best shows 更新!', (
      tester,
    ) async {
      await pump(tester, badge(const OneRepMax(actualKg: 100), pending: 102.5));
      expect(find.text('更新!'), findsOneWidget);
      await pump(tester, badge(const OneRepMax(actualKg: 100), pending: 100));
      expect(find.text('更新!'), findsNothing);
      await pump(tester, badge(const OneRepMax(estimatedKg: 80), pending: 50));
      expect(find.text('更新!'), findsNothing); // below the estimate
      await pump(tester, badge(const OneRepMax(estimatedKg: 80), pending: 85));
      expect(find.text('更新!'), findsOneWidget);
    });
  });
}
