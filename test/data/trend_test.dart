import 'package:flutter_app/data/energy.dart';
import 'package:flutter_app/data/models/body_weight_entry.dart';
import 'package:flutter_app/data/models/energy_profile.dart';
import 'package:flutter_app/data/models/meal.dart';
import 'package:flutter_app/screens/meal_charts.dart';
import 'package:flutter_test/flutter_test.dart';

EnergyEstimator noEnergy() =>
    EnergyEstimator(profile: null, weights: const [], sessions: const []);

void main() {
  final end = DateTime(2026, 12, 14);

  test('day ranges have 7 / 14 / 30 buckets ending on the end day', () {
    for (final (r, n) in [
      (TrendRange.d7, 7),
      (TrendRange.d14, 14),
      (TrendRange.d30, 30),
    ]) {
      final d = buildTrend(
        end: end,
        range: r,
        byDay: const {},
        estimator: noEnergy(),
      );
      expect(d.buckets.length, n);
      expect(d.buckets.last.date, end);
      expect(d.loggedDays, 0);
      expect(d.avgIntake, isNull);
    }
  });

  test('1y averages each month over the days that have meals', () {
    final byDay = {
      DateTime(2026, 12, 1): const MacroTotals(100, 50, 200), // 1650 kcal
      DateTime(2026, 12, 10): const MacroTotals(200, 70, 300), // 2630
      DateTime(2026, 11, 5): const MacroTotals(50, 20, 100),
      DateTime(2025, 11, 5): const MacroTotals(999, 999, 999), // out of range
    };
    final d = buildTrend(
      end: end,
      range: TrendRange.y1,
      byDay: byDay,
      estimator: noEnergy(),
    );
    expect(d.buckets.length, 12);
    expect(d.buckets.first.date, DateTime(2026, 1, 1));
    expect(d.buckets.last.date, DateTime(2026, 12, 1));
    final dec = d.buckets.last;
    expect(dec.logged, 2);
    expect(dec.macros!.protein, 150);
    expect(dec.macros!.fat, 60);
    expect(dec.macros!.carbs, 250);
    expect(dec.intake, closeTo((1650 + 2630) / 2, 1e-9));
    final nov = d.buckets[10];
    expect(nov.logged, 1);
    expect(nov.macros!.protein, 50);
    // empty months are empty, not zero-averaged
    expect(d.buckets.first.macros, isNull);
    expect(d.buckets.first.intake, 0);
    expect(d.loggedDays, 3); // the 2025 day is outside the window
  });

  test('10y averages each year; spend is averaged over logged days only', () {
    final est = EnergyEstimator(
      profile: const EnergyProfile(sex: Sex.male, age: 30, heightCm: 175),
      weights: [BodyWeightEntry(id: 'w', date: DateTime(2020, 1, 1), kg: 80)],
      sessions: const [],
    );
    final byDay = {
      DateTime(2026, 3, 1): const MacroTotals(100, 50, 200),
      DateTime(2026, 9, 1): const MacroTotals(120, 60, 220),
      DateTime(2024, 6, 1): const MacroTotals(80, 40, 160),
    };
    final d = buildTrend(
      end: end,
      range: TrendRange.y10,
      byDay: byDay,
      estimator: est,
    );
    expect(d.buckets.length, 10);
    expect(d.buckets.first.date, DateTime(2017, 1, 1));
    expect(d.buckets.last.date, DateTime(2026, 1, 1));
    final y26 = d.buckets.last;
    expect(y26.logged, 2);
    expect(y26.macros!.protein, 110);
    expect(y26.spend, closeTo(est.on(DateTime(2026, 3, 1))!.total, 1e-6));
    expect(d.buckets[7].logged, 1); // 2024
    expect(d.buckets[8].macros, isNull); // 2025: no data
    expect(d.buckets[8].spend, isNull);
    expect(d.avgMacros!.protein, closeTo((100 + 120 + 80) / 3, 1e-9));
  });
}
