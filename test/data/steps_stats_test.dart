import 'package:flutter_app/data/steps_stats.dart';
import 'package:flutter_app/screens/meal_charts.dart' show TrendRange;
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2025, 6, 10, 15);
  DateTime d(int day) => DateTime(2025, 6, day);

  group('stepsStreak (through yesterday)', () {
    test('counts back from yesterday, ignoring today', () {
      final s = {d(9): 9000, d(8): 8000, d(7): 8500, d(10): 100};
      expect(stepsStreak(s, 8000, today), 3);
    });

    test('an unfinished (or missing) today never breaks the streak', () {
      final s = {d(9): 9000, d(8): 9000};
      expect(stepsStreak(s, 8000, today), 2);
      s[d(10)] = 10; // a low partial count for today
      expect(stepsStreak(s, 8000, today), 2);
    });

    test('yesterday below goal or missing = 0', () {
      expect(stepsStreak({d(9): 7999, d(8): 9000}, 8000, today), 0);
      expect(stepsStreak({d(8): 9000}, 8000, today), 0);
      expect(stepsStreak({}, 8000, today), 0);
    });

    test('a gap ends the run; exactly the goal counts', () {
      final s = {d(9): 8000, d(8): 8000, d(6): 20000};
      expect(stepsStreak(s, 8000, today), 2);
    });

    test('crosses month boundaries', () {
      final now = DateTime(2025, 7, 2);
      final s = {
        DateTime(2025, 7, 1): 9000,
        DateTime(2025, 6, 30): 9000,
        DateTime(2025, 6, 29): 9000,
      };
      expect(stepsStreak(s, 9000, now), 3);
    });
  });

  test('bestStepsStreak finds the longest run up to yesterday', () {
    final s = {
      d(1): 9000, d(2): 9000, d(3): 9000, d(4): 1000, // run of 3
      d(6): 9000, d(7): 9000, // run of 2
      d(10): 9000, // today: excluded
    };
    expect(bestStepsStreak(s, 8000, today), 3);
    expect(bestStepsStreak({}, 8000, today), 0);
  });

  group('defaultStepsDay', () {
    test('yesterday while it is empty, otherwise today', () {
      expect(defaultStepsDay({}, today), d(9));
      expect(defaultStepsDay({d(9): 5000}, today), d(10));
    });
  });

  group('buildStepsTrend', () {
    test('7 days: one bucket per day, null when not entered', () {
      final t = buildStepsTrend(
        end: today,
        range: TrendRange.d7,
        steps: {d(10): 6000, d(9): 10000, d(1): 99999},
        goal: 8000,
      );
      expect(t.buckets.length, 7);
      expect(t.buckets.first.date, d(4));
      expect(t.buckets.last.value, 6000);
      expect(t.buckets[5].value, 10000);
      expect(t.buckets[0].value, isNull);
      expect(t.enteredDays, 2);
      expect(t.goalDays, 1);
      expect(t.average, 8000);
    });

    test('30 days window includes older entries', () {
      final t = buildStepsTrend(
        end: today,
        range: TrendRange.d30,
        steps: {d(1): 4000},
      );
      expect(t.buckets.length, 30);
      expect(t.enteredDays, 1);
      expect(t.goalDays, 0);
    });

    test('1 year: monthly average per entered day', () {
      final t = buildStepsTrend(
        end: today,
        range: TrendRange.y1,
        steps: {
          DateTime(2025, 6, 1): 6000,
          DateTime(2025, 6, 2): 10000,
          DateTime(2025, 5, 20): 4000,
          DateTime(2024, 1, 5): 1, // outside the 12 months
        },
      );
      expect(t.buckets.length, 12);
      expect(t.buckets.last.date, DateTime(2025, 6, 1));
      expect(t.buckets.last.value, 8000);
      expect(t.buckets.last.days, 2);
      expect(t.buckets[10].value, 4000);
      expect(t.buckets.first.value, isNull);
      expect(t.enteredDays, 3);
    });

    test('10 years: yearly buckets', () {
      final t = buildStepsTrend(
        end: today,
        range: TrendRange.y10,
        steps: {DateTime(2020, 3, 3): 7000, DateTime(2025, 6, 1): 9000},
      );
      expect(t.buckets.length, 10);
      expect(t.buckets.first.date, DateTime(2016, 1, 1));
      expect(t.buckets[4].value, 7000);
      expect(t.buckets.last.value, 9000);
    });

    test('no data: no average', () {
      final t = buildStepsTrend(
        end: today,
        range: TrendRange.d14,
        steps: {},
        goal: 8000,
      );
      expect(t.average, isNull);
      expect(t.enteredDays, 0);
    });
  });
}
