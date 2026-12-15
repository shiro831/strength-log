import 'models/exercise_def.dart';
import 'models/taxonomy.dart';
import 'models/workout_session.dart';
import 'strength_calc.dart';

enum PaceMessage {
  noData, // never trained
  trainedToday, // a session finished today
  streakAtRisk, // streak alive, nothing yet this week, week nearly over
  streakAlive, // streak alive, nothing yet this week
  streakBroken, // had a streak, it ended
  goodPace, // avg >= 2 / week
  steadyPace, // avg >= 1 / week
  lowPace, // below 1 / week
}

/// Weekly-rhythm statistics. Weeks run Monday..Sunday; a week "counts" when at
/// least one finished session starts in it, so the streak is forgiving
/// (one session a week keeps it alive).
class TrainingStats {
  TrainingStats._({
    required this.streakWeeks,
    required this.bestStreakWeeks,
    required this.thisWeek,
    required this.paceSessionsPerWeek,
    required this.paceWeeks,
    required this.thisMonth,
    required this.lastMonth,
    required this.message,
    required this.daysLeftInWeek,
    required this.totalSessions,
    required this.totalDays,
    required this.weekStart,
    required this.weekTrained,
  });

  /// Consecutive trained weeks ending with this week (or last week while this
  /// week has no session yet - the current week never breaks a streak).
  final int streakWeeks;
  final int bestStreakWeeks;
  final int thisWeek;

  /// Average sessions per week over the last [paceWeeks] weeks.
  final double paceSessionsPerWeek;
  final int paceWeeks;
  final int thisMonth;
  final int lastMonth;
  final PaceMessage message;

  /// Days remaining in this week including today (7 on Monday, 1 on Sunday).
  final int daysLeftInWeek;
  final int totalSessions;

  /// Number of distinct calendar days with at least one finished workout.
  final int totalDays;

  /// Monday 00:00 of the current week, and for Mon..Sun whether a finished
  /// session started that day. Today's slot is `now.weekday - 1`.
  final DateTime weekStart;
  final List<bool> weekTrained;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// [sessions] must be finished sessions. [now] is injectable for tests.
  factory TrainingStats.from(Iterable<WorkoutSession> sessions, DateTime now) {
    final done = sessions.where((s) => !s.isInProgress).toList();
    // Weeks are keyed by their Monday, as day numbers (DST-safe).
    int key(DateTime d) {
      final m = startOfWeek(d);
      return DateTime.utc(m.year, m.month, m.day).millisecondsSinceEpoch ~/
          86400000;
    }

    final perWeek = <int, int>{};
    for (final s in done) {
      perWeek[key(s.startedAt)] = (perWeek[key(s.startedAt)] ?? 0) + 1;
    }
    final curKey = key(now);
    int count(int k) => perWeek[k] ?? 0;
    const week = 7;

    // Current streak.
    var k = count(curKey) > 0 ? curKey : curKey - week;
    var streak = 0;
    while (count(k) > 0) {
      streak++;
      k -= week;
    }

    // Best streak ever.
    var best = 0;
    final keys = perWeek.keys.toList()..sort();
    var run = 0;
    int? prev;
    for (final w in keys) {
      run = (prev != null && w - prev == week) ? run + 1 : 1;
      if (run > best) best = run;
      prev = w;
    }

    // Pace: the last up-to-4 COMPLETED weeks (not before the first session).
    var paceWeeks = 0;
    var paceSessions = 0;
    if (keys.isNotEmpty) {
      final first = keys.first;
      for (var i = 1; i <= 4; i++) {
        final w = curKey - week * i;
        if (w < first) break;
        paceWeeks++;
        paceSessions += count(w);
      }
    }
    double pace;
    if (paceWeeks == 0) {
      // First week of use: no finished week yet, show what has happened so far.
      pace = count(curKey).toDouble();
    } else {
      pace = paceSessions / paceWeeks;
    }

    int inMonth(int y, int m) => done
        .where((s) => s.startedAt.year == y && s.startedAt.month == m)
        .length;
    final lastM = DateTime(now.year, now.month - 1, 1);

    final today = _day(now);
    final trainedToday = done.any((s) => _day(s.startedAt) == today);
    final daysLeft = 7 - (now.weekday - DateTime.monday);
    final thisWeekCount = count(curKey);
    final weekStart = startOfWeek(now);
    final weekTrained = List<bool>.filled(7, false);
    for (final s in done) {
      if (key(s.startedAt) == curKey) {
        weekTrained[s.startedAt.weekday - 1] = true;
      }
    }

    final PaceMessage msg;
    if (done.isEmpty) {
      msg = PaceMessage.noData;
    } else if (trainedToday) {
      msg = PaceMessage.trainedToday;
    } else if (thisWeekCount == 0 && streak > 0) {
      msg = daysLeft <= 3 ? PaceMessage.streakAtRisk : PaceMessage.streakAlive;
    } else if (streak == 0) {
      msg = PaceMessage.streakBroken;
    } else if (pace >= 2) {
      msg = PaceMessage.goodPace;
    } else if (pace >= 1) {
      msg = PaceMessage.steadyPace;
    } else {
      msg = PaceMessage.lowPace;
    }

    return TrainingStats._(
      streakWeeks: streak,
      bestStreakWeeks: best,
      thisWeek: thisWeekCount,
      paceSessionsPerWeek: pace,
      paceWeeks: paceWeeks,
      thisMonth: inMonth(now.year, now.month),
      lastMonth: inMonth(lastM.year, lastM.month),
      message: msg,
      daysLeftInWeek: daysLeft,
      totalSessions: done.length,
      totalDays: done.map((x) => _day(x.startedAt)).toSet().length,
      weekStart: DateTime(weekStart.year, weekStart.month, weekStart.day),
      weekTrained: weekTrained,
    );
  }
}

/// For every calendar day with a finished workout, the body parts trained that
/// day (at most [maxGroups], most working sets first). The primary muscle of
/// each exercise counts; a second group is only listed when it got a real share
/// of the sets (>= 40% of the top group), so one accessory set doesn't add noise.
Map<DateTime, List<MuscleGroup>> dayMuscleGroups(
  Iterable<WorkoutSession> sessions,
  Map<String, ExerciseDef> defs, {
  int maxGroups = 2,
}) {
  final perDay = <DateTime, Map<MuscleGroup, int>>{};
  for (final s in sessions) {
    if (s.isInProgress) continue;
    final day = DateTime(s.startedAt.year, s.startedAt.month, s.startedAt.day);
    for (final e in s.exercises) {
      final def = defs[e.exerciseId];
      if (def == null) continue;
      final n = e.workingSets.isNotEmpty ? e.workingSets.length : e.sets.length;
      if (n == 0) continue;
      final m = perDay.putIfAbsent(day, () => {});
      final g = def.primary.groupFor(bodyweight: def.isBodyweight);
      m[g] = (m[g] ?? 0) + n;
    }
  }
  final out = <DateTime, List<MuscleGroup>>{};
  perDay.forEach((day, m) {
    final list = m.entries.toList()
      ..sort((a, b) {
        final c = b.value.compareTo(a.value);
        return c != 0 ? c : a.key.index.compareTo(b.key.index);
      });
    final top = list.first.value;
    out[day] = [
      for (final e in list)
        if (e.value * 10 >= top * 4) e.key,
    ].take(maxGroups).toList();
  });
  return out;
}
