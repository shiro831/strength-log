import 'dart:convert';
import 'dart:io';

import 'package:flutter_app/data/app_database.dart';
import 'package:flutter_app/data/models/app_settings.dart';
import 'package:flutter_app/data/models/body_weight_entry.dart';
import 'package:flutter_app/data/models/exercise_def.dart';
import 'package:flutter_app/data/models/meal.dart';
import 'package:flutter_app/data/models/meal_preset.dart';
import 'package:flutter_app/data/models/plan.dart';
import 'package:flutter_app/data/models/routine.dart';
import 'package:flutter_app/data/models/taxonomy.dart';
import 'package:flutter_app/data/models/workout_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

/// Everything the app stores, written out and read back into an EMPTY
/// database, must come back identical.
void main() {
  late Directory dir;
  late AppDatabase db;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('full_backup');
    Hive.init(dir.path);
    db = await AppDatabase.open();
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Map<String, dynamic> stable(String json) {
    final m = Map<String, dynamic>.from(jsonDecode(json) as Map);
    m.remove('exportedAt');
    return m;
  }

  Future<void> fillEverything() async {
    await db.saveSettings(
      const AppSettings(
        unit: WeightUnit.lb,
        language: 'en',
        defaultRestSec: 120,
        barKg: 15,
        companion: 'dog',
        sex: 'male',
        age: 34,
        heightCm: 175.5,
        activity: 'active',
      ),
    );
    await db.setSteps(DateTime(2025, 3, 3), 8421);
    await db.setSteps(DateTime(2025, 3, 4), 12034);
    final start = DateTime(2025, 3, 3, 18);
    await db.saveSession(
      WorkoutSession(
        id: 's1',
        startedAt: start,
        endedAt: start.add(const Duration(minutes: 55)),
        note: 'ベンチ好調',
        exercises: [
          SessionExercise(
            exerciseId: 'bench_press',
            sets: [
              SetEntry(
                weightKg: 82.5,
                reps: 6,
                rpe: 9,
                completedAt: start.add(const Duration(minutes: 3)),
                plannedRestSec: 150,
              ),
              SetEntry(
                weightKg: 20,
                reps: 12,
                isWarmup: true,
                completedAt: start.add(const Duration(minutes: 1)),
              ),
            ],
          ),
          SessionExercise(
            exerciseId: 'pull_up',
            sets: [
              SetEntry(
                weightKg: 10,
                reps: 8,
                completedAt: start.add(const Duration(minutes: 10)),
              ),
            ],
          ),
        ],
      ),
    );
    // an unfinished (in-progress) workout too
    await db.saveSession(
      WorkoutSession(id: 's2', startedAt: DateTime(2025, 3, 5, 7)),
    );
    await db.saveRoutine(
      Routine(
        id: 'r1',
        name: '胸の日',
        updatedAt: DateTime(2025, 3, 1),
        items: const [
          RoutineItem(
            exerciseId: 'bench_press',
            targetSets: 4,
            repsMin: 5,
            repsMax: 8,
            restSec: 150,
          ),
        ],
      ),
    );
    await db.saveBodyWeight(
      BodyWeightEntry(
        id: 'w1',
        date: DateTime(2025, 3, 2),
        kg: 72.4,
        bodyFatPercent: 15.5,
      ),
    );
    await db.saveBodyWeight(
      BodyWeightEntry(id: 'w2', date: DateTime(2025, 3, 9), kg: 73.1),
    );
    await db.saveCustomExercise(
      const ExerciseDef(
        id: 'custom_x',
        nameJa: '自作種目',
        nameEn: 'My lift',
        aliases: ['mylift'],
        primary: Muscle.chest,
        secondary: [Muscle.triceps],
        equipment: Equipment.dumbbell,
        defaultRestSec: 75,
        isCustom: true,
      ),
    );
    await db.setRestOverride('bench_press', 180);
    await db.saveMeal(
      Meal(
        id: 'm1',
        date: DateTime(2025, 3, 3, 12, 30),
        slot: MealSlot.lunch,
        name: '鮭定食',
        protein: 32.5,
        fat: 12,
        carbs: 80,
        note: 'ご飯大盛り',
        ai: true,
      ),
    );
    await db.saveMeal(
      Meal(
        id: 'm2',
        date: DateTime(2025, 3, 3, 8),
        slot: MealSlot.breakfast,
        name: '卵とバナナ',
        protein: 14,
        fat: 10,
        carbs: 30,
        note: '',
        ai: false,
      ),
    );
    await db.saveMealPresets(const [
      MealPreset(
        id: 'p1',
        name: 'プロテイン',
        slot: MealSlot.snack,
        protein: 20,
        fat: 1.5,
        carbs: 3,
      ),
      MealPreset(id: 'p2', name: 'ご飯', protein: 3.8, fat: 0.5, carbs: 55),
    ]);
    await db.saveTrainingPlan(
      const TrainingPlan(
        sessionsPerWeek: 5,
        groups: [MuscleGroup.chest, MuscleGroup.back, MuscleGroup.legs],
        recoveryHours: 48,
        blockedWeekdays: [3, 7],
      ),
    );
    await db.savePlannedDays([
      PlannedDay(DateTime(2025, 3, 20), const [MuscleGroup.chest]),
      PlannedDay(DateTime(2025, 3, 22), const [
        MuscleGroup.back,
        MuscleGroup.arms,
      ]),
    ]);
    await db.saveNutritionGoal(
      const NutritionGoal(
        mode: GoalMode.bulk,
        protein: 160,
        fat: 70,
        carbs: 380,
      ),
    );
  }

  test('export -> wipe -> import(replace) gives an identical export', () async {
    await fillEverything();
    final before = db.exportBackup();

    await db.clearAll();
    expect(db.allSessions(), isEmpty);
    expect(db.allMeals(), isEmpty);

    final s = await db.importBackup(before, replace: true);
    expect(s.sessions, 2);
    expect(s.routines, 1);
    expect(s.bodyWeights, 2);
    expect(s.customExercises, 1);
    expect(s.meals, 2);
    expect(s.steps, 2);

    final after = db.exportBackup();
    expect(stable(after), stable(before));

    // spot-check the values the UI actually reads
    expect(db.settings.unit, WeightUnit.lb);
    expect(db.settings.companion, 'dog');
    expect(db.settings.heightCm, 175.5);
    expect(db.getSession('s1')!.exercises.first.sets.first.rpe, 9);
    expect(db.getSession('s2')!.endedAt, isNull);
    expect(db.mealPresets().length, 2);
    expect(db.mealPresets().first.name, 'プロテイン');
    expect(db.customExercises().single.nameJa, '自作種目');
    expect(db.plannedDays().length, 2);
    expect(db.trainingPlan!.blockedWeekdays, [3, 7]);
    expect(db.nutritionGoal!.protein, 160);
    expect(db.allBodyWeights().first.bodyFatPercent, anyOf(15.5, isNull));
    expect(db.stepsOn(DateTime(2025, 3, 3)), 8421);
    expect(db.stepsOn(DateTime(2025, 3, 4, 23, 59)), 12034);
  });

  test('importing the same file twice (merge) does not duplicate', () async {
    await fillEverything();
    final json = db.exportBackup();
    await db.importBackup(json);
    await db.importBackup(json);
    expect(db.allSessions().length, 2);
    expect(db.allMeals().length, 2);
    expect(db.mealPresets().length, 2);
    expect(db.allBodyWeights().length, 2);
    expect(db.plannedDays().length, 2);
  });

  test(
    'backup survives being copied through text (UTF-8 round trip)',
    () async {
      await fillEverything();
      final json = db.exportBackup();
      final bytes = utf8.encode(json);
      await db.clearAll();
      await db.importBackup(utf8.decode(bytes), replace: true);
      expect(db.allMeals().firstWhere((m) => m.id == 'm1').name, '鮭定食');
      expect(db.getSession('s1')!.note, 'ベンチ好調');
    },
  );
}
