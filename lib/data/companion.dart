import 'models/body_weight_entry.dart';
import 'models/workout_session.dart';
import 'strength_calc.dart';
import 'training_stats.dart';

/// Looks of the companion's body, driven by how heavy the big three are
/// relative to body weight.
enum CompanionStage { rookie, athlete, buff }

/// XP, level and body stage of the home-screen companion. Everything is
/// derived from the saved sessions, so it never drifts out of sync, survives
/// import/export and can never be lost. Nothing is ever subtracted: resting
/// only makes the companion look tired, and one workout cheers it up again.
class CompanionState {
  CompanionState._({
    required this.xp,
    required this.level,
    required this.xpIntoLevel,
    required this.xpForNext,
    required this.stage,
    required this.liftRatio,
    required this.bodyWeightKnown,
    required this.tired,
    required this.nextStageRatio,
  });

  final int xp;
  final int level;

  /// XP gathered inside the current level, and the size of this level.
  final int xpIntoLevel;
  final int xpForNext;
  final CompanionStage stage;

  /// Best estimated 1RM of bench + squat + deadlift divided by body weight.
  final double liftRatio;
  final bool bodyWeightKnown;

  /// The weekly streak is broken (a whole week was skipped).
  final bool tired;

  /// Ratio needed for the next body stage, null at the top stage.
  final double? nextStageRatio;

  double get levelProgress => xpForNext == 0 ? 1 : xpIntoLevel / xpForNext;

  // ---- tuning knobs ----
  static const bigThree = ['bench_press', 'squat', 'deadlift'];
  static const athleteRatio = 3.0; // total of 3 lifts / body weight
  static const buffRatio = 4.5;
  static const assumedBodyKg = 70.0; // when no body weight is logged
  static const _levelStep = 60; // level L needs 60 * L * (L-1) / 2 XP

  static int xpToReach(int level) => _levelStep * level * (level - 1) ~/ 2;

  /// XP earned by [sessions] (finished). Per session: 20 for showing up,
  /// 1 per working set (max 20), up to 20 for volume, +15 per exercise that
  /// beat its earlier best 1RM. Per trained week: 5 x streak length (max 6).
  static int xpFor(Iterable<WorkoutSession> sessions) {
    final done = sessions.where((s) => !s.isInProgress).toList()
      ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    var xp = 0;
    final best = <String, double>{};
    for (final s in done) {
      var sets = 0;
      var vol = 0.0;
      for (final e in s.exercises) {
        final w = e.workingSets;
        sets += w.length;
        vol += w.fold(0.0, (a, x) => a + x.volume);
        var top = 0.0;
        for (final x in w) {
          final v = epley1RM(x.weightKg, x.reps);
          if (v > top) top = v;
        }
        final prev = best[e.exerciseId] ?? 0;
        if (prev > 0 && top > prev + 0.0001) xp += 15;
        if (top > prev) best[e.exerciseId] = top;
      }
      if (sets == 0) continue;
      xp += 20 + (sets > 20 ? 20 : sets) + (vol / 500).clamp(0, 20).round();
    }
    // Weekly streak bonus (once per trained week).
    int key(DateTime d) {
      final m = startOfWeek(d);
      return DateTime.utc(m.year, m.month, m.day).millisecondsSinceEpoch ~/
          86400000;
    }

    final weeks = <int>{
      for (final s in done)
        if (s.totalSets > 0) key(s.startedAt),
    }.toList()..sort();
    var chain = 0;
    int? prev;
    for (final w in weeks) {
      chain = (prev != null && w - prev == 7) ? chain + 1 : 1;
      xp += 5 * (chain > 6 ? 6 : chain);
      prev = w;
    }
    return xp;
  }

  factory CompanionState.from(
    Iterable<WorkoutSession> sessions,
    Iterable<BodyWeightEntry> bodyWeights,
    DateTime now,
  ) {
    final done = sessions.where((s) => !s.isInProgress).toList();
    final xp = xpFor(done);
    var level = 1;
    while (xp >= xpToReach(level + 1)) {
      level++;
    }
    final base = xpToReach(level);
    final next = xpToReach(level + 1);

    // Best 1RM per big-three lift, across every finished session.
    final best = <String, double>{};
    for (final s in done) {
      for (final e in s.exercises) {
        if (!bigThree.contains(e.exerciseId)) continue;
        final v = StrengthCalc.bestEstimate(e.workingSets);
        if (v > (best[e.exerciseId] ?? 0)) best[e.exerciseId] = v;
      }
    }
    final total = best.values.fold(0.0, (a, b) => a + b);
    final bws = bodyWeights.where((b) => b.kg > 0).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final bwKnown = bws.isNotEmpty;
    final bw = bwKnown ? bws.first.kg : assumedBodyKg;
    final ratio = total / bw;

    final stage = ratio >= buffRatio
        ? CompanionStage.buff
        : (ratio >= athleteRatio
              ? CompanionStage.athlete
              : CompanionStage.rookie);

    final stats = TrainingStats.from(done, now);
    return CompanionState._(
      xp: xp,
      level: level,
      xpIntoLevel: xp - base,
      xpForNext: next - base,
      stage: stage,
      liftRatio: ratio,
      bodyWeightKnown: bwKnown,
      tired: done.isNotEmpty && stats.streakWeeks == 0,
      nextStageRatio: switch (stage) {
        CompanionStage.rookie => athleteRatio,
        CompanionStage.athlete => buffRatio,
        CompanionStage.buff => null,
      },
    );
  }
}
