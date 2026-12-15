import 'models/exercise_def.dart';
import 'models/taxonomy.dart';
import 'models/workout_session.dart';

/// Epley estimated one-rep max. Returns 0 when it is not meaningful
/// (no load, no reps, or very high reps where the formula is unreliable).
double epley1RM(double weightKg, int reps, {int maxReps = 30}) {
  if (weightKg <= 0 || reps <= 0 || reps > maxReps) return 0;
  if (reps == 1) return weightKg;
  return weightKg * (1 + reps / 30.0);
}

/// Monday 00:00 of the week containing [d].
DateTime startOfWeek(DateTime d) {
  final day = DateTime(d.year, d.month, d.day);
  return day.subtract(Duration(days: day.weekday - DateTime.monday));
}

class ExercisePRs {
  /// Heaviest weight lifted for each rep count (working sets).
  final Map<int, double> bestWeightAtReps;
  final double bestE1RM;
  final double bestSetVolume;
  final DateTime? bestE1RMDate;

  const ExercisePRs({
    required this.bestWeightAtReps,
    required this.bestE1RM,
    required this.bestSetVolume,
    this.bestE1RMDate,
  });

  static const empty = ExercisePRs(
    bestWeightAtReps: {},
    bestE1RM: 0,
    bestSetVolume: 0,
  );

  double get heaviest => bestWeightAtReps.isEmpty
      ? 0
      : bestWeightAtReps.values.reduce((a, b) => a > b ? a : b);
}

class LastPerformance {
  final DateTime date;
  final List<SetEntry> sets; // working sets, in order
  const LastPerformance(this.date, this.sets);
}

/// Heaviest weight lifted for exactly one rep ("1RM", actually performed), and
/// an estimated 1RM as a fallback for lifters who never did a single.
class OneRepMax {
  const OneRepMax({this.actualKg, this.estimatedKg = 0, this.todayKg});

  /// Best weight for a set of exactly 1 rep (history + today). Null = never.
  final double? actualKg;

  /// Best Epley estimate (history + today); 0 when there is no usable set.
  final double estimatedKg;

  /// Best single done in the session in progress, if any.
  final double? todayKg;

  bool get hasActual => actualKg != null;
}

class StrengthCalc {
  StrengthCalc._();

  /// Heaviest working set of exactly one rep in [sets], or null.
  static double? bestSingle(Iterable<SetEntry> sets) {
    double? best;
    for (final s in sets) {
      if (s.isWarmup || s.reps != 1) continue;
      if (best == null || s.weightKg > best) best = s.weightKg;
    }
    return best;
  }

  /// Best Epley estimate among the working sets in [sets] only (no history).
  /// 0 when there is nothing usable.
  static double bestEstimate(Iterable<SetEntry> sets) {
    var best = 0.0;
    for (final s in sets) {
      if (s.isWarmup) continue;
      final e = epley1RM(s.weightKg, s.reps);
      if (e > best) best = e;
    }
    return best;
  }

  /// 1RM summary for [exerciseId]: finished history plus the working sets of
  /// the session in progress ([today]).
  static OneRepMax oneRepMax(
    String exerciseId,
    Iterable<WorkoutSession> history,
    Iterable<SetEntry> today,
  ) {
    final base = prs(exerciseId, history);
    final histSingle = base.bestWeightAtReps[1];
    final todaySingle = bestSingle(today);
    double? actual = histSingle;
    if (todaySingle != null && (actual == null || todaySingle > actual)) {
      actual = todaySingle;
    }
    var est = base.bestE1RM;
    for (final s in today) {
      if (s.isWarmup) continue;
      final e = epley1RM(s.weightKg, s.reps);
      if (e > est) est = e;
    }
    return OneRepMax(actualKg: actual, estimatedKg: est, todayKg: todaySingle);
  }

  /// Only finished sessions feed stats. The in-progress session is excluded.
  static Iterable<WorkoutSession> _finished(
    Iterable<WorkoutSession> sessions,
  ) => sessions.where((s) => !s.isInProgress);

  /// Every finished session that has working sets of [exerciseId], oldest
  /// first (for the history chart).
  static List<LastPerformance> performances(
    String exerciseId,
    Iterable<WorkoutSession> sessions,
  ) {
    final out = <LastPerformance>[];
    for (final s in _finished(sessions)) {
      final sets = s.exercises
          .where((e) => e.exerciseId == exerciseId)
          .expand((e) => e.workingSets)
          .toList();
      if (sets.isNotEmpty) out.add(LastPerformance(s.startedAt, sets));
    }
    out.sort((a, b) => a.date.compareTo(b.date));
    return out;
  }

  /// Most recent finished session containing working sets of [exerciseId].
  static LastPerformance? lastPerformance(
    String exerciseId,
    Iterable<WorkoutSession> sessions, {
    String? excludeSessionId,
  }) {
    WorkoutSession? best;
    List<SetEntry>? bestSets;
    for (final s in _finished(sessions)) {
      if (s.id == excludeSessionId) continue;
      final sets = s.exercises
          .where((e) => e.exerciseId == exerciseId)
          .expand((e) => e.workingSets)
          .toList();
      if (sets.isEmpty) continue;
      if (best == null || s.startedAt.isAfter(best.startedAt)) {
        best = s;
        bestSets = sets;
      }
    }
    if (best == null) return null;
    return LastPerformance(best.startedAt, bestSets!);
  }

  /// The finished session in which the lifter hit their best set of
  /// [exerciseId] (highest estimated 1RM; reps break ties and decide when no
  /// load was used). Returns that session's working sets, for comparison charts.
  static LastPerformance? bestPerformance(
    String exerciseId,
    Iterable<WorkoutSession> sessions, {
    String? excludeSessionId,
  }) {
    WorkoutSession? bestS;
    List<SetEntry>? bestSets;
    var bestE = -1.0;
    var bestR = -1;
    for (final s in _finished(sessions)) {
      if (s.id == excludeSessionId) continue;
      final sets = s.exercises
          .where((e) => e.exerciseId == exerciseId)
          .expand((e) => e.workingSets)
          .toList();
      for (final set in sets) {
        if (set.reps <= 0) continue;
        final e1 = epley1RM(set.weightKg, set.reps);
        final better =
            e1 > bestE ||
            (e1 == bestE && set.reps > bestR) ||
            (e1 == bestE &&
                set.reps == bestR &&
                bestS != null &&
                s.startedAt.isAfter(bestS.startedAt));
        if (better) {
          bestE = e1;
          bestR = set.reps;
          bestS = s;
          bestSets = sets;
        }
      }
    }
    if (bestS == null) return null;
    return LastPerformance(bestS.startedAt, bestSets!);
  }

  static ExercisePRs prs(
    String exerciseId,
    Iterable<WorkoutSession> sessions, {
    String? excludeSessionId,
  }) {
    final byReps = <int, double>{};
    var bestE1 = 0.0;
    DateTime? bestE1Date;
    var bestVol = 0.0;

    for (final s in _finished(sessions)) {
      if (s.id == excludeSessionId) continue;
      for (final e in s.exercises.where((e) => e.exerciseId == exerciseId)) {
        for (final set in e.workingSets) {
          if (set.reps <= 0) continue;
          final prev = byReps[set.reps];
          if (prev == null || set.weightKg > prev) {
            byReps[set.reps] = set.weightKg;
          }
          final e1 = epley1RM(set.weightKg, set.reps);
          if (e1 > bestE1) {
            bestE1 = e1;
            bestE1Date = set.completedAt;
          }
          if (set.volume > bestVol) bestVol = set.volume;
        }
      }
    }
    return ExercisePRs(
      bestWeightAtReps: byReps,
      bestE1RM: bestE1,
      bestSetVolume: bestVol,
      bestE1RMDate: bestE1Date,
    );
  }

  /// Which records would [set] break relative to [existing] history?
  static List<String> brokenRecords(SetEntry set, ExercisePRs existing) {
    if (set.isWarmup || set.reps <= 0) return const [];
    final out = <String>[];
    final prevAtReps = existing.bestWeightAtReps[set.reps];
    final hasHistory = existing.bestWeightAtReps.isNotEmpty;
    if (hasHistory && set.weightKg > 0) {
      if (prevAtReps == null || set.weightKg > prevAtReps) out.add('rep');
      if (epley1RM(set.weightKg, set.reps) > existing.bestE1RM) out.add('e1rm');
    }
    return out;
  }

  /// Best estimated 1RM per finished session, oldest first (chart data).
  static List<({DateTime date, double e1rm})> e1rmTrend(
    String exerciseId,
    Iterable<WorkoutSession> sessions,
  ) {
    final out = <({DateTime date, double e1rm})>[];
    for (final s in _finished(sessions)) {
      var best = 0.0;
      for (final e in s.exercises.where((e) => e.exerciseId == exerciseId)) {
        for (final set in e.workingSets) {
          final v = epley1RM(set.weightKg, set.reps);
          if (v > best) best = v;
        }
      }
      if (best > 0) out.add((date: s.startedAt, e1rm: best));
    }
    out.sort((a, b) => a.date.compareTo(b.date));
    return out;
  }

  /// Working sets per muscle in the week starting [weekStart].
  /// Primary muscle counts 1 per set; each secondary muscle counts 0.5.
  static Map<Muscle, double> weeklySetsPerMuscle(
    Iterable<WorkoutSession> sessions,
    Map<String, ExerciseDef> defs,
    DateTime weekStart,
  ) {
    final from = DateTime(weekStart.year, weekStart.month, weekStart.day);
    final to = from.add(const Duration(days: 7));
    final out = <Muscle, double>{};
    for (final s in _finished(sessions)) {
      if (s.startedAt.isBefore(from) || !s.startedAt.isBefore(to)) continue;
      for (final e in s.exercises) {
        final def = defs[e.exerciseId];
        if (def == null) continue;
        final n = e.workingSets.length;
        if (n == 0) continue;
        out[def.primary] = (out[def.primary] ?? 0) + n;
        for (final m in def.secondary) {
          out[m] = (out[m] ?? 0) + n * 0.5;
        }
      }
    }
    return out;
  }

  /// Most reps in one working set with NO added load for [exerciseId] across
  /// finished sessions (null when never done).
  static int? bestBodyweightReps(
    String exerciseId,
    Iterable<WorkoutSession> sessions, {
    String? excludeSessionId,
  }) {
    int? best;
    for (final s in _finished(sessions)) {
      if (s.id == excludeSessionId) continue;
      for (final e in s.exercises) {
        if (e.exerciseId != exerciseId) continue;
        for (final w in e.workingSets) {
          if (w.weightKg == 0 && (best == null || w.reps > best)) best = w.reps;
        }
      }
    }
    return best;
  }

  /// Reps done in working sets of bodyweight exercises with NO added load
  /// (they add nothing to volume, so they are counted separately).
  static int bodyweightReps(
    Iterable<WorkoutSession> sessions,
    Map<String, ExerciseDef> defs,
  ) {
    var n = 0;
    for (final s in sessions) {
      for (final e in s.exercises) {
        if (!(defs[e.exerciseId]?.isBodyweight ?? false)) continue;
        for (final w in e.workingSets) {
          if (w.weightKg == 0) n += w.reps;
        }
      }
    }
    return n;
  }

  /// Working sets and reps of one session split into "added load" volume and
  /// plain-bodyweight reps. [allBodyweight] is true when every working set
  /// belongs to a bodyweight exercise without added load.
  static ({int sets, int reps, bool allBodyweight}) bodyweightSummary(
    WorkoutSession session,
    Map<String, ExerciseDef> defs,
  ) {
    var sets = 0, reps = 0;
    var all = true;
    for (final e in session.exercises) {
      final bw = defs[e.exerciseId]?.isBodyweight ?? false;
      for (final w in e.workingSets) {
        sets++;
        reps += w.reps;
        if (!bw || w.weightKg != 0) all = false;
      }
    }
    return (sets: sets, reps: reps, allBodyweight: all && sets > 0);
  }

  /// Total volume (kg) per week start, oldest first.
  static List<({DateTime weekStart, double volumeKg})> weeklyVolume(
    Iterable<WorkoutSession> sessions,
  ) {
    final map = <DateTime, double>{};
    for (final s in _finished(sessions)) {
      final w = startOfWeek(s.startedAt);
      map[w] = (map[w] ?? 0) + s.totalVolumeKg;
    }
    final keys = map.keys.toList()..sort();
    return [for (final k in keys) (weekStart: k, volumeKg: map[k]!)];
  }

  /// Number of distinct training days in the week starting [weekStart].
  static int trainingDaysInWeek(
    Iterable<WorkoutSession> sessions,
    DateTime weekStart,
  ) {
    final from = DateTime(weekStart.year, weekStart.month, weekStart.day);
    final to = from.add(const Duration(days: 7));
    final days = <DateTime>{};
    for (final s in _finished(sessions)) {
      if (s.startedAt.isBefore(from) || !s.startedAt.isBefore(to)) continue;
      days.add(DateTime(s.startedAt.year, s.startedAt.month, s.startedAt.day));
    }
    return days.length;
  }
}
