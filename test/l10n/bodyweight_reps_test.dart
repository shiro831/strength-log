import 'package:flutter_app/data/models/exercise_def.dart';
import 'package:flutter_app/data/models/taxonomy.dart';
import 'package:flutter_app/data/models/workout_session.dart';
import 'package:flutter_app/data/strength_calc.dart';
import 'package:flutter_app/l10n/format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final d = DateTime(2025, 12, 1, 18);
  SetEntry se(double kg, int reps, {bool warm = false}) =>
      SetEntry(weightKg: kg, reps: reps, isWarmup: warm, completedAt: d);
  WorkoutSession ses(String id, List<SessionExercise> ex) => WorkoutSession(
    id: id,
    startedAt: d,
    endedAt: d.add(const Duration(minutes: 30)),
    exercises: ex,
  );
  const defs = {
    'push_up': ExerciseDef(
      id: 'push_up',
      nameJa: '腕立て',
      nameEn: 'Push-Up',
      primary: Muscle.chest,
      equipment: Equipment.bodyweight,
    ),
    'dips': ExerciseDef(
      id: 'dips',
      nameJa: 'ディップス',
      nameEn: 'Dips',
      primary: Muscle.chest,
      equipment: Equipment.bodyweight,
    ),
    'bench_press': ExerciseDef(
      id: 'bench_press',
      nameJa: 'ベンチ',
      nameEn: 'Bench',
      primary: Muscle.chest,
      equipment: Equipment.barbell,
    ),
  };

  group('formatSetLine', () {
    test('plain bodyweight leads with reps, never 0', () {
      expect(formatSetLine(0, 20, WeightUnit.kg, bodyweight: true), '20回');
      expect(
        formatSetLine(0, 20, WeightUnit.kg, bodyweight: true, ja: false),
        '20 reps',
      );
    });
    test('added / assisted load keeps BW+x', () {
      expect(
        formatSetLine(15, 8, WeightUnit.kg, bodyweight: true),
        'BW+15 × 8',
      );
      expect(
        formatSetLine(-10, 8, WeightUnit.kg, bodyweight: true),
        'BW-10 × 8',
      );
    });
    test('weighted lifts are unchanged', () {
      expect(formatSetLine(60, 5, WeightUnit.kg), contains('60'));
    });
  });

  test('summary and delta text', () {
    expect(
      formatSetsSummary(
        sets: 3,
        reps: 52,
        volumeKg: 0,
        unit: WeightUnit.kg,
        ja: true,
        allBodyweight: true,
      ),
      '3 セット · 計52回',
    );
    expect(
      formatRepsDelta(lastReps: 18, nowReps: 20, ja: true),
      '前回 18回 → 今回 20回 (+2)',
    );
    expect(
      formatRepsDelta(lastReps: 20, nowReps: 20, ja: true),
      contains('±0'),
    );
    expect(formatRepsDelta(lastReps: null, nowReps: 5, ja: true), isNull);
  });

  group('StrengthCalc', () {
    test('bodyweightReps counts only no-load working sets', () {
      final s = ses('a', [
        SessionExercise(
          exerciseId: 'push_up',
          sets: [se(0, 20, warm: true), se(0, 15), se(0, 12)],
        ),
        SessionExercise(exerciseId: 'dips', sets: [se(10, 8), se(0, 6)]),
        SessionExercise(exerciseId: 'bench_press', sets: [se(60, 5)]),
      ]);
      expect(StrengthCalc.bodyweightReps([s], defs), 15 + 12 + 6);
    });

    test('bodyweightSummary: all-bodyweight vs mixed', () {
      final only = ses('a', [
        SessionExercise(exerciseId: 'push_up', sets: [se(0, 15), se(0, 12)]),
      ]);
      final b = StrengthCalc.bodyweightSummary(only, defs);
      expect((b.sets, b.reps, b.allBodyweight), (2, 27, true));
      final mixed = ses('b', [
        SessionExercise(exerciseId: 'push_up', sets: [se(0, 15)]),
        SessionExercise(exerciseId: 'bench_press', sets: [se(60, 5)]),
      ]);
      expect(
        StrengthCalc.bodyweightSummary(mixed, defs).allBodyweight,
        isFalse,
      );
    });

    test('bestBodyweightReps ignores loaded sets and the excluded session', () {
      final a = ses('a', [
        SessionExercise(exerciseId: 'push_up', sets: [se(0, 18), se(10, 30)]),
      ]);
      final b = ses('b', [
        SessionExercise(exerciseId: 'push_up', sets: [se(0, 25)]),
      ]);
      expect(StrengthCalc.bestBodyweightReps('push_up', [a, b]), 25);
      expect(
        StrengthCalc.bestBodyweightReps('push_up', [
          a,
          b,
        ], excludeSessionId: 'b'),
        18,
      );
      expect(StrengthCalc.bestBodyweightReps('dips', [a, b]), isNull);
    });
  });
}
