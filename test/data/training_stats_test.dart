import 'package:flutter_app/data/models/workout_session.dart';
import 'package:flutter_app/data/training_stats.dart';
import 'package:flutter_test/flutter_test.dart';

WorkoutSession s(DateTime d) => WorkoutSession(
  id: d.toIso8601String(),
  startedAt: d,
  endedAt: d.add(const Duration(minutes: 45)),
);

void main() {
  // Wed 2025-12-17 (week starts Mon 12-15)
  final now = DateTime(2025, 12, 17, 20);

  test('no sessions', () {
    final st = TrainingStats.from([], now);
    expect(st.streakWeeks, 0);
    expect(st.message, PaceMessage.noData);
    expect(st.thisMonth, 0);
  });

  test('streak counts consecutive weeks incl. this week', () {
    final st = TrainingStats.from([
      s(DateTime(2025, 12, 16, 18)), // this week (Tue)
      s(DateTime(2025, 12, 9, 18)), // last week
      s(DateTime(2025, 12, 2, 18)),
      s(DateTime(2025, 11, 18, 18)), // gap week 11-24 -> breaks
    ], now);
    expect(st.streakWeeks, 3);
    expect(st.bestStreakWeeks, 3);
    expect(st.thisWeek, 1);
  });

  test('current week without a session does not break the streak yet', () {
    final st = TrainingStats.from([
      s(DateTime(2025, 12, 9, 18)),
      s(DateTime(2025, 12, 2, 18)),
    ], now);
    expect(st.streakWeeks, 2);
    expect(st.message, PaceMessage.streakAlive); // Wed: 5 days left
  });

  test('streak at risk late in the week', () {
    final sun = DateTime(2025, 12, 21, 10);
    final st = TrainingStats.from([s(DateTime(2025, 12, 10, 18))], sun);
    expect(st.streakWeeks, 1);
    expect(st.daysLeftInWeek, 1);
    expect(st.message, PaceMessage.streakAtRisk);
  });

  test('streak is broken after a missed full week', () {
    final st = TrainingStats.from([s(DateTime(2025, 11, 25, 18))], now);
    expect(st.streakWeeks, 0);
    expect(st.message, PaceMessage.streakBroken);
  });

  test('trained today wins the message', () {
    final st = TrainingStats.from([s(DateTime(2025, 12, 17, 9))], now);
    expect(st.message, PaceMessage.trainedToday);
  });

  test(
    'pace = average over the last completed weeks, not before first use',
    () {
      // 4 completed weeks: 3,2,1,2 sessions -> 2.0/wk ; this week: 1
      final days = <DateTime>[
        for (final d in [8, 10, 12]) DateTime(2025, 12, d, 18), // wk 12-08: 3
        for (final d in [1, 4]) DateTime(2025, 12, d, 18), // wk 12-01: 2
        DateTime(2025, 11, 26, 18), // wk 11-24: 1
        for (final d in [17, 20]) DateTime(2025, 11, d, 18), // wk 11-17: 2
        DateTime(2025, 12, 16, 18), // this week
      ];
      final st = TrainingStats.from(days.map(s), now);
      expect(st.paceWeeks, 4);
      expect(st.paceSessionsPerWeek, 2.0);
      expect(st.message, PaceMessage.goodPace);

      // Only 2 weeks of history: average over those 2 weeks only.
      final st2 = TrainingStats.from([
        s(DateTime(2025, 12, 9, 18)),
        s(DateTime(2025, 12, 16, 18)),
      ], now);
      expect(st2.paceWeeks, 1);
      expect(st2.paceSessionsPerWeek, 1.0);
    },
  );

  test('this / last month incl. January rollover', () {
    final jan = DateTime(2026, 1, 8, 12);
    final st = TrainingStats.from([
      s(DateTime(2026, 1, 3, 18)),
      s(DateTime(2025, 12, 30, 18)),
      s(DateTime(2025, 12, 1, 18)),
      s(DateTime(2025, 11, 30, 18)),
    ], jan);
    expect(st.thisMonth, 1);
    expect(st.lastMonth, 2);
  });

  test('in-progress sessions are ignored', () {
    final st = TrainingStats.from([
      WorkoutSession(id: 'x', startedAt: DateTime(2025, 12, 17, 9)),
    ], now);
    expect(st.totalSessions, 0);
    expect(st.message, PaceMessage.noData);
  });

  test('best streak survives a later break', () {
    final st = TrainingStats.from([
      s(DateTime(2025, 10, 7, 18)),
      s(DateTime(2025, 10, 14, 18)),
      s(DateTime(2025, 10, 21, 18)),
      s(DateTime(2025, 10, 28, 18)),
      s(DateTime(2025, 12, 16, 18)),
    ], now);
    expect(st.bestStreakWeeks, 4);
    expect(st.streakWeeks, 1);
  });

  test('weekTrained marks each trained day Mon..Sun of this week only', () {
    final st = TrainingStats.from([
      s(DateTime(2025, 12, 15, 9)), // Mon (this week)
      s(DateTime(2025, 12, 17, 7)), // Wed = today
      s(DateTime(2025, 12, 14, 20)), // Sun of LAST week -> not shown
    ], now);
    expect(st.weekStart, DateTime(2025, 12, 15));
    expect(st.weekTrained, [true, false, true, false, false, false, false]);
  });

  test('totalDays counts distinct calendar days, not sessions', () {
    final st = TrainingStats.from([
      s(DateTime(2025, 12, 16, 8)),
      s(DateTime(2025, 12, 16, 19)), // same day
      s(DateTime(2025, 12, 10, 18)),
      s(DateTime(2025, 11, 2, 18)),
    ], now);
    expect(st.totalSessions, 4);
    expect(st.totalDays, 3);
    expect(TrainingStats.from([], now).totalDays, 0);
  });
}
