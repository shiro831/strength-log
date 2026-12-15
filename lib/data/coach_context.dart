import 'dart:math' as math;

import 'energy.dart';
import 'models/body_weight_entry.dart';
import 'models/exercise_def.dart';
import 'models/meal.dart';
import 'models/plan.dart';
import 'models/taxonomy.dart';
import 'models/workout_session.dart';
import 'models/app_settings.dart';
import 'strength_calc.dart';

DateTime _d(DateTime x) => DateTime(x.year, x.month, x.day);

double _r(double v, [int digits = 0]) {
  final m = math.pow(10, digits);
  return (v * m).round() / m;
}

/// Compact, numbers-only summary of the user's recent history that is sent to
/// the AI coach (no names, photos or notes). Pure so it can be tested.
Map<String, dynamic> buildCoachContext({
  required DateTime now,
  required AppSettings settings,
  required List<Meal> meals,
  required List<WorkoutSession> sessions,
  required List<BodyWeightEntry> weights,
  required Map<String, ExerciseDef> defs,
  TrainingPlan? plan,
  NutritionGoal? goal,
}) {
  final today = _d(now);
  final done = sessions.where((s) => !s.isInProgress).toList();
  final est = EnergyEstimator(
    profile: settings.energyProfile,
    weights: weights,
    sessions: done,
  );
  final byDay = macrosByDay(meals);
  final sorted = [...weights]..sort((a, b) => a.date.compareTo(b.date));

  Map<String, dynamic> intakeAvg(DateTime from, DateTime toExcl) {
    var n = 0;
    var p = 0.0, f = 0.0, c = 0.0, k = 0.0, spend = 0.0;
    var spendDays = 0;
    for (
      var d = from;
      d.isBefore(toExcl);
      d = DateTime(d.year, d.month, d.day + 1)
    ) {
      final m = byDay[d];
      if (m == null) continue;
      n++;
      p += m.protein;
      f += m.fat;
      c += m.carbs;
      k += m.kcal;
      final e = est.on(d);
      if (e != null) {
        spend += e.total;
        spendDays++;
      }
    }
    return {
      'days_logged': n,
      if (n > 0) ...{
        'avg_kcal': _r(k / n),
        'avg_protein_g': _r(p / n),
        'avg_fat_g': _r(f / n),
        'avg_carbs_g': _r(c / n),
      },
      if (spendDays > 0) 'avg_est_expenditure_kcal': _r(spend / spendDays),
    };
  }

  Map<String, dynamic> trainAgg(DateTime from, DateTime toExcl) {
    final inRange = done
        .where(
          (s) => !s.startedAt.isBefore(from) && s.startedAt.isBefore(toExcl),
        )
        .toList();
    final groupSets = <MuscleGroup, double>{};
    var sets = 0;
    var minutes = 0;
    for (final s in inRange) {
      minutes += s.duration().inMinutes;
      for (final e in s.exercises) {
        final def = defs[e.exerciseId];
        final n = e.workingSets.length;
        sets += n;
        if (def != null && n > 0) {
          final g = def.primary.groupFor(bodyweight: def.isBodyweight);
          groupSets[g] = (groupSets[g] ?? 0) + n;
        }
      }
    }
    return {
      'sessions': inRange.length,
      'working_sets': sets,
      'minutes': minutes,
      'sets_by_body_part': {
        for (final e in groupSets.entries) e.key.en: _r(e.value),
      },
    };
  }

  double? weightAt(DateTime day) {
    final end = day.add(const Duration(days: 1));
    BodyWeightEntry? best;
    for (final w in sorted) {
      if (w.date.isBefore(end)) best = w;
    }
    return best?.kg;
  }

  // Daily detail for the last 14 days.
  final daily = <Map<String, dynamic>>[];
  for (var i = 13; i >= 0; i--) {
    final d = DateTime(today.year, today.month, today.day - i);
    final m = byDay[d];
    final e = est.on(d);
    final ss = done.where((s) => _d(s.startedAt) == d).toList();
    daily.add({
      'date':
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
      if (m != null) ...{
        'kcal': _r(m.kcal),
        'protein_g': _r(m.protein),
        'fat_g': _r(m.fat),
        'carbs_g': _r(m.carbs),
      },
      if (e != null) 'est_expenditure_kcal': _r(e.total),
      if (ss.isNotEmpty)
        'workout_minutes': ss.fold<int>(
          0,
          (n, s) => n + s.duration().inMinutes,
        ),
    });
  }

  final weeks = <Map<String, dynamic>>[];
  final thisMonday = startOfWeek(today);
  for (var w = 7; w >= 0; w--) {
    final from = DateTime(
      thisMonday.year,
      thisMonday.month,
      thisMonday.day - 7 * w,
    );
    final to = DateTime(from.year, from.month, from.day + 7);
    weeks.add({
      'week_start':
          '${from.year}-${from.month.toString().padLeft(2, '0')}-${from.day.toString().padLeft(2, '0')}',
      'intake': intakeAvg(from, to),
      'training': trainAgg(from, to),
      if (weightAt(to.subtract(const Duration(days: 1))) != null)
        'body_weight_kg': _r(
          weightAt(to.subtract(const Duration(days: 1)))!,
          1,
        ),
    });
  }

  final months = <Map<String, dynamic>>[];
  for (var m = 5; m >= 0; m--) {
    final from = DateTime(today.year, today.month - m, 1);
    final to = DateTime(from.year, from.month + 1, 1);
    months.add({
      'month': '${from.year}-${from.month.toString().padLeft(2, '0')}',
      'intake': intakeAvg(from, to),
      'training': trainAgg(from, to),
      if (weightAt(to.subtract(const Duration(days: 1))) != null &&
          !to.subtract(const Duration(days: 1)).isAfter(today))
        'body_weight_kg_end': _r(
          weightAt(to.subtract(const Duration(days: 1)))!,
          1,
        ),
    });
  }

  // Strength trends: best e1RM of the last 30 days vs the 30 days before.
  final counts = <String, int>{};
  for (final s in done) {
    for (final e in s.exercises) {
      counts[e.exerciseId] = (counts[e.exerciseId] ?? 0) + e.workingSets.length;
    }
  }
  final top = counts.keys.toList()
    ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  final strength = <Map<String, dynamic>>[];
  for (final id in top.take(5)) {
    final trend = StrengthCalc.e1rmTrend(id, done);
    double? best(DateTime from, DateTime to) {
      double? b;
      for (final p in trend) {
        if (!p.date.isBefore(from) && p.date.isBefore(to)) {
          if (b == null || p.e1rm > b) b = p.e1rm;
        }
      }
      return b;
    }

    final end = today.add(const Duration(days: 1));
    final recent = best(end.subtract(const Duration(days: 30)), end);
    final before = best(
      end.subtract(const Duration(days: 60)),
      end.subtract(const Duration(days: 30)),
    );
    strength.add({
      'exercise': defs[id]?.nameEn ?? id,
      if (recent != null) 'best_est_1rm_kg_last_30d': _r(recent, 1),
      if (before != null) 'best_est_1rm_kg_prev_30d': _r(before, 1),
    });
  }

  final p = settings.energyProfile;
  final lastW = sorted.isEmpty ? null : sorted.last.kg;
  return {
    'today':
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}',
    'profile': {
      if (p != null) ...{
        'sex': p.sex.id,
        'age': p.age,
        'height_cm': p.heightCm,
        'activity_outside_training': p.activity.id,
      },
      if (lastW != null) 'body_weight_kg': _r(lastW, 1),
    },
    'nutrition_goal': goal == null
        ? null
        : {
            'mode': goal.mode.id,
            'kcal': _r(goal.kcal),
            'protein_g': goal.protein,
            'fat_g': goal.fat,
            'carbs_g': goal.carbs,
          },
    'training_plan': plan == null
        ? null
        : {
            'sessions_per_week': plan.sessionsPerWeek,
            'body_parts': [for (final g in plan.groups) g.en],
            'recovery_hours': plan.recoveryHours,
          },
    'last_14_days': daily,
    'last_8_weeks': weeks,
    'last_6_months': months,
    'strength_trends': strength,
  };
}
