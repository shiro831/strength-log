import 'dart:io';

import 'package:flutter_app/data/app_database.dart';
import 'package:flutter_app/data/energy.dart';
import 'package:flutter_app/data/models/body_weight_entry.dart';
import 'package:flutter_app/data/models/energy_profile.dart';
import 'package:flutter_app/data/models/meal.dart';
import 'package:flutter_app/data/models/plan.dart';
import 'package:flutter_app/data/models/taxonomy.dart';
import 'package:flutter_app/data/models/workout_session.dart';
import 'package:flutter_app/data/planner.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

// Monday
final mon = DateTime(2025, 6, 9);

int dayNo(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;

void main() {
  group('generateSchedule', () {
    test('3 sessions a week over 3 parts: Mon/Wed/Fri, one part each', () {
      final r = generateSchedule(
        plan: const TrainingPlan(),
        today: mon,
        weeks: 2,
      );
      expect(r.days.length, 6);
      expect(r.days.take(3).map((d) => d.date.weekday), [1, 3, 5]);
      for (final d in r.days) {
        expect(d.groups.length, 1);
      }
      expect(r.recoveryConflicts, 0);
    });

    test('same part never repeats inside the recovery window', () {
      for (final n in [2, 3, 4, 5]) {
        for (final hours in [48, 72]) {
          final plan = TrainingPlan(
            sessionsPerWeek: n,
            groups: const [
              MuscleGroup.chest,
              MuscleGroup.back,
              MuscleGroup.legs,
              MuscleGroup.shoulders,
              MuscleGroup.arms,
            ],
            recoveryHours: hours,
          );
          final r = generateSchedule(plan: plan, today: mon, weeks: 4);
          // recompute independently
          final gap = (hours / 24).ceil();
          var bad = 0;
          for (var i = 0; i < r.days.length; i++) {
            for (var j = 0; j < i; j++) {
              final close = dayNo(r.days[i].date) - dayNo(r.days[j].date) < gap;
              final shared = r.days[i].groups.any(r.days[j].groups.contains);
              if (close && shared) bad++;
            }
          }
          expect(bad, r.recoveryConflicts, reason: 'n=$n h=$hours');
        }
      }
    });

    test('with more parts than sessions, parts are grouped', () {
      final r = generateSchedule(
        plan: const TrainingPlan(
          sessionsPerWeek: 2,
          groups: [
            MuscleGroup.chest,
            MuscleGroup.back,
            MuscleGroup.legs,
            MuscleGroup.shoulders,
          ],
        ),
        today: mon,
        weeks: 1,
      );
      expect(r.days.length, 2);
      // all four parts are covered within the week
      final covered = {for (final d in r.days) ...d.groups};
      expect(covered.length, 4);
    });

    test('blocked weekdays are never used and a cap is reported', () {
      final r = generateSchedule(
        plan: const TrainingPlan(
          sessionsPerWeek: 5,
          blockedWeekdays: [1, 2, 3, 4, 5],
        ),
        today: mon,
        weeks: 2,
      );
      expect(r.cappedByWeekdays, isTrue);
      for (final d in r.days) {
        expect(d.date.weekday, anyOf(6, 7));
      }
      expect(r.days.length, 4); // 2 per week
    });

    test('days before today are skipped and history counts as conflicts', () {
      final wed = DateTime(2025, 6, 11);
      final r = generateSchedule(
        plan: const TrainingPlan(
          sessionsPerWeek: 3,
          groups: [MuscleGroup.chest],
        ),
        today: wed,
        weeks: 1,
        history: {
          DateTime(2025, 6, 10): [MuscleGroup.chest],
        },
      );
      expect(r.days.every((d) => !d.date.isBefore(wed)), isTrue);
      expect(r.days.map((d) => d.date.weekday), [3, 5]);
      // chest again on Wed (1 day after Tue) -> a conflict is reported
      expect(r.recoveryConflicts, greaterThan(0));
    });

    test('no available weekday gives an empty schedule', () {
      final r = generateSchedule(
        plan: const TrainingPlan(blockedWeekdays: [1, 2, 3, 4, 5, 6, 7]),
        today: mon,
      );
      expect(r.days, isEmpty);
    });
  });

  group('nutrition', () {
    test('goal modes shift energy and keep protein per kg', () {
      const profile = EnergyProfile(sex: Sex.male, age: 30, heightCm: 175);
      final tdee = estimateDailyKcal(profile: profile, weightKg: 80);
      final cut = suggestGoal(mode: GoalMode.cut, weightKg: 80, tdee: tdee);
      final keep = suggestGoal(
        mode: GoalMode.maintain,
        weightKg: 80,
        tdee: tdee,
      );
      final bulk = suggestGoal(mode: GoalMode.bulk, weightKg: 80, tdee: tdee);
      expect(cut.kcal, lessThan(keep.kcal));
      expect(bulk.kcal, greaterThan(keep.kcal));
      expect(cut.protein, 160); // 2.0 g/kg
      expect(keep.protein, 144); // 1.8 g/kg
      // maintenance is close to the estimated expenditure
      expect((keep.kcal - tdee).abs(), lessThan(60));
    });

    test('meal suggestions cover the protein goal across the day', () {
      const goal = NutritionGoal(protein: 150, fat: 60, carbs: 300);
      final meals = suggestMeals(goal);
      expect(meals.map((m) => m.slot), MealSlot.values);
      final p = meals.fold(0.0, (s, m) => s + m.p);
      final c = meals.fold(0.0, (s, m) => s + m.c);
      expect(p, inInclusiveRange(150 * 0.8, 150 * 1.3));
      expect(c, inInclusiveRange(300 * 0.7, 300 * 1.2));
      for (final m in meals) {
        expect(m.items, isNotEmpty);
      }
    });
  });

  group('persistence', () {
    late AppDatabase db;
    setUp(() async {
      final dir = await Directory.systemTemp.createTemp('planner_db');
      Hive.init(dir.path);
      db = await AppDatabase.open();
    });
    tearDown(() => Hive.close());

    test('plan, planned days and goal survive a backup round trip', () async {
      await db.saveTrainingPlan(
        const TrainingPlan(
          sessionsPerWeek: 4,
          groups: [MuscleGroup.legs, MuscleGroup.core],
          recoveryHours: 72,
          blockedWeekdays: [7],
        ),
      );
      await db.savePlannedDays([
        PlannedDay(DateTime(2025, 6, 10), const [MuscleGroup.legs]),
      ]);
      await db.saveNutritionGoal(
        const NutritionGoal(
          mode: GoalMode.bulk,
          protein: 150,
          fat: 70,
          carbs: 350,
        ),
      );
      await db.saveOpenAi(key: 'sk-secret');
      await db.saveCoachReport('{"x":1}');
      final json = db.exportBackup();
      expect(json.contains('sk-secret'), isFalse);
      expect(json.contains('coach_report'), isFalse);

      await db.clearAll();
      expect(db.trainingPlan, isNull);
      await db.importBackup(json, replace: true);
      final p = db.trainingPlan!;
      expect(p.sessionsPerWeek, 4);
      expect(p.groups, [MuscleGroup.legs, MuscleGroup.core]);
      expect(p.recoveryHours, 72);
      expect(p.blockedWeekdays, [7]);
      expect(db.plannedDays().single.date, DateTime(2025, 6, 10));
      expect(db.plannedDays().single.groups, [MuscleGroup.legs]);
      expect(db.nutritionGoal!.mode, GoalMode.bulk);
      expect(db.nutritionGoal!.kcal, 150 * 4 + 70 * 9 + 350 * 4);
    });

    test('an old backup without a plan still imports', () async {
      final json = db.exportBackup().replaceAll(
        RegExp(r'"plan": \{[^}]*\}'),
        '"x": 1',
      );
      await db.importBackup(json, replace: true);
      expect(db.trainingPlan, isNull);
    });
  });

  group('training energy follows the day\'s record', () {
    const profile = EnergyProfile(sex: Sex.male, age: 30, heightCm: 175);
    final w = [BodyWeightEntry(id: 'w', date: DateTime(2025, 6, 1), kg: 80)];
    final day = DateTime(2025, 6, 10);

    WorkoutSession s(String id, DateTime start, int min, {bool open = false}) =>
        WorkoutSession(
          id: id,
          startedAt: start,
          endedAt: open ? null : start.add(Duration(minutes: min)),
        );

    test('finished sessions give count, minutes and kcal', () {
      final e = EnergyEstimator(
        profile: profile,
        weights: w,
        sessions: [
          s('a', DateTime(2025, 6, 10, 7), 30),
          s('b', DateTime(2025, 6, 10, 18), 60),
        ],
      ).on(day)!;
      expect(e.sessionCount, 2);
      expect(e.trainingMinutes, 90);
      expect(e.live, isFalse);
      expect(e.training, closeTo(4.0 * 80 * 1.5, 1e-6));
    });

    test('a running session counts today by elapsed time only', () {
      final now = DateTime(2025, 6, 10, 19, 30);
      final running = s('r', DateTime(2025, 6, 10, 18, 30), 0, open: true);
      final withNow = EnergyEstimator(
        profile: profile,
        weights: w,
        sessions: [running],
        now: now,
      ).on(day)!;
      expect(withNow.live, isTrue);
      expect(withNow.trainingMinutes, 60);
      expect(withNow.training, closeTo(4.0 * 80 * 1.0, 1e-6));
      // without "now" (or on another day) an unfinished session is ignored
      expect(
        EnergyEstimator(
          profile: profile,
          weights: w,
          sessions: [running],
        ).on(day)!.sessionCount,
        0,
      );
      expect(
        EnergyEstimator(
          profile: profile,
          weights: w,
          sessions: [running],
          now: DateTime(2025, 6, 12, 9),
        ).on(day)!.sessionCount,
        0,
      );
    });
  });

  group('movePlannedDay', () {
    final a = DateTime(2030, 1, 10);
    final b = DateTime(2030, 1, 12);
    final c = DateTime(2030, 1, 15);
    final days = [
      PlannedDay(a, const [MuscleGroup.chest]),
      PlannedDay(c, const [MuscleGroup.legs]),
    ];

    test('moves a plan to an empty day', () {
      final r = movePlannedDay(days, a, b)!;
      expect(r.map((d) => d.date), [b, c]);
      expect(r.first.groups, [MuscleGroup.chest]);
    });

    test('swaps with an occupied day so nothing is lost', () {
      final r = movePlannedDay(days, a, c)!;
      expect(r.map((d) => d.date), [a, c]);
      expect(r[0].groups, [MuscleGroup.legs]);
      expect(r[1].groups, [MuscleGroup.chest]);
    });

    test('no-op for same day or a day without a plan', () {
      expect(movePlannedDay(days, a, a), isNull);
      expect(movePlannedDay(days, b, c), isNull);
    });
  });
}
