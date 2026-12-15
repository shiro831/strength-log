import 'package:flutter_app/data/exercise_library.dart';
import 'package:flutter_app/data/models/taxonomy.dart';
import 'package:flutter_app/data/models/workout_session.dart';
import 'package:flutter_app/data/routine_presets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('presets cover chest, shoulders, legs, core, arms', () {
    expect(kRoutinePresets.map((p) => p.nameJa), [
      '胸の日',
      '肩の日',
      '脚の日',
      'コアの日',
      '腕の日',
      '自重・上半身（器具なし）',
      '自重・下半身（器具なし）',
    ]);
    expect(kRoutinePresets.map((p) => p.id).toSet().length, 7);
  });

  test('every preset exercise exists and values are sane', () {
    for (final p in kRoutinePresets) {
      expect(p.items.length, greaterThanOrEqualTo(4));
      for (final i in p.items) {
        expect(
          kBuiltInById.containsKey(i.exerciseId),
          isTrue,
          reason: i.exerciseId,
        );
        expect(i.repsMin <= i.repsMax, isTrue);
        expect(i.targetSets, inInclusiveRange(1, 10));
      }
    }
  });

  test('bodyweight presets use only no-equipment exercises', () {
    for (final id in ['preset_bw_upper', 'preset_bw_lower']) {
      final p = kRoutinePresets.firstWhere((p) => p.id == id);
      for (final i in p.items) {
        expect(
          kBuiltInById[i.exerciseId]!.isBodyweight,
          isTrue,
          reason: i.exerciseId,
        );
      }
    }
    Set<Muscle> muscles(String id) => {
      for (final i in kRoutinePresets.firstWhere((p) => p.id == id).items)
        kBuiltInById[i.exerciseId]!.primary,
    };
    expect(
      muscles('preset_bw_upper'),
      containsAll([
        Muscle.chest,
        Muscle.shoulders,
        Muscle.triceps,
        Muscle.back,
      ]),
    );
    expect(
      muscles('preset_bw_lower'),
      containsAll([
        Muscle.quads,
        Muscle.hamstrings,
        Muscle.glutes,
        Muscle.calves,
      ]),
    );
  });

  test('routineItemsFromSession uses working sets, rep range and rest', () {
    final d = DateTime(2025, 12, 1, 18);
    SetEntry se(int reps, {bool warm = false}) =>
        SetEntry(weightKg: 50, reps: reps, isWarmup: warm, completedAt: d);
    final session = WorkoutSession(
      id: 'x',
      startedAt: d,
      endedAt: d.add(const Duration(minutes: 40)),
      exercises: [
        SessionExercise(
          exerciseId: 'bench_press',
          sets: [se(12, warm: true), se(8), se(6), se(7)],
        ),
        SessionExercise(exerciseId: 'squat', sets: [se(5, warm: true)]),
        const SessionExercise(exerciseId: 'plank'),
      ],
    );
    final items = routineItemsFromSession(session, (id) => id.length * 10);
    expect(items.length, 3);
    expect(items[0].exerciseId, 'bench_press');
    expect(items[0].targetSets, 3); // warm-up excluded
    expect(items[0].repsMin, 6);
    expect(items[0].repsMax, 8);
    expect(items[0].restSec, 'bench_press'.length * 10);
    // only warm-up sets recorded -> falls back to them
    expect(items[1].targetSets, 1);
    expect(items[1].repsMin, 5);
    // nothing recorded -> sensible defaults
    expect(items[2].targetSets, 3);
    expect(items[2].repsMin, 8);
    expect(items[2].repsMax, 12);
  });
}
