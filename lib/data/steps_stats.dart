import '../screens/meal_charts.dart' show TrendRange;

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Number of consecutive days, ending **yesterday**, whose step count reached
/// [goal]. Today is left out on purpose: its count is not known until the day
/// is over, so an unfinished day can neither extend nor break the streak.
int stepsStreak(Map<DateTime, int> steps, int goal, DateTime today) {
  final t = _day(today);
  var n = 0;
  var d = DateTime(t.year, t.month, t.day - 1);
  while ((steps[d] ?? 0) >= goal) {
    n++;
    d = DateTime(d.year, d.month, d.day - 1);
  }
  return n;
}

/// Longest run of consecutive goal-reaching days up to and including
/// yesterday.
int bestStepsStreak(Map<DateTime, int> steps, int goal, DateTime today) {
  final t = _day(today);
  final yesterday = DateTime(t.year, t.month, t.day - 1);
  final days =
      steps.entries
          .where((e) => e.value >= goal && !e.key.isAfter(yesterday))
          .map((e) => _day(e.key))
          .toList()
        ..sort();
  var best = 0, run = 0;
  DateTime? prev;
  for (final d in days) {
    if (prev != null && DateTime(prev.year, prev.month, prev.day + 1) == d) {
      run++;
    } else {
      run = 1;
    }
    if (run > best) best = run;
    prev = d;
  }
  return best;
}

/// Which day the entry dialog should open on from the home card. Counts are
/// usually typed in the morning for the day before, so yesterday comes first
/// while it is empty; otherwise today.
DateTime defaultStepsDay(Map<DateTime, int> steps, DateTime today) {
  final t = _day(today);
  final y = DateTime(t.year, t.month, t.day - 1);
  return steps.containsKey(y) ? t : y;
}

/// One bar of the steps chart: a day, or a month / year average over the days
/// that have a count.
class StepsBucket {
  const StepsBucket({
    required this.date,
    required this.value,
    required this.days,
  });

  /// The day, the first of the month, or Jan 1 of the year.
  final DateTime date;

  /// Steps (average per entered day for month / year buckets); null if none.
  final double? value;

  /// Number of days with a count in this bucket.
  final int days;
}

class StepsTrend {
  const StepsTrend({
    required this.buckets,
    required this.enteredDays,
    required this.goalDays,
    this.average,
  });
  final List<StepsBucket> buckets;

  /// Days with a count inside the window.
  final int enteredDays;

  /// Of those, days that reached the goal (0 when there is no goal).
  final int goalDays;

  /// Mean steps over the entered days, null when there are none.
  final double? average;
}

StepsTrend buildStepsTrend({
  required DateTime end,
  required TrendRange range,
  required Map<DateTime, int> steps,
  int? goal,
}) {
  final e = _day(end);
  final buckets = <StepsBucket>[];
  late DateTime windowStart;

  switch (range) {
    case TrendRange.d7:
    case TrendRange.d14:
    case TrendRange.d30:
      final n = range == TrendRange.d7
          ? 7
          : (range == TrendRange.d14 ? 14 : 30);
      for (var i = n - 1; i >= 0; i--) {
        final d = DateTime(e.year, e.month, e.day - i);
        final v = steps[d];
        buckets.add(
          StepsBucket(date: d, value: v?.toDouble(), days: v == null ? 0 : 1),
        );
      }
      windowStart = buckets.first.date;
    case TrendRange.y1:
    case TrendRange.y10:
      final monthly = range == TrendRange.y1;
      final n = monthly ? 12 : 10;
      final slots = [
        for (var i = n - 1; i >= 0; i--)
          monthly
              ? DateTime(e.year, e.month - i, 1)
              : DateTime(e.year - i, 1, 1),
      ];
      windowStart = slots.first;
      DateTime keyOf(DateTime d) =>
          monthly ? DateTime(d.year, d.month, 1) : DateTime(d.year, 1, 1);
      final sum = {for (final s in slots) s: 0};
      final cnt = {for (final s in slots) s: 0};
      for (final en in steps.entries) {
        if (en.key.isBefore(windowStart) || en.key.isAfter(e)) continue;
        final k = keyOf(en.key);
        if (!sum.containsKey(k)) continue;
        sum[k] = sum[k]! + en.value;
        cnt[k] = cnt[k]! + 1;
      }
      for (final s in slots) {
        final c = cnt[s]!;
        buckets.add(
          StepsBucket(date: s, value: c == 0 ? null : sum[s]! / c, days: c),
        );
      }
  }

  var total = 0, days = 0, goalDays = 0;
  for (final en in steps.entries) {
    if (en.key.isBefore(windowStart) || en.key.isAfter(e)) continue;
    total += en.value;
    days++;
    if (goal != null && en.value >= goal) goalDays++;
  }
  return StepsTrend(
    buckets: buckets,
    enteredDays: days,
    goalDays: goalDays,
    average: days == 0 ? null : total / days,
  );
}
