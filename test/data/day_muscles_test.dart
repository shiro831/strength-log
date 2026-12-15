import 'package:flutter_app/data/exercise_library.dart';
import 'package:flutter_app/data/models/taxonomy.dart';
import 'package:flutter_app/data/models/workout_session.dart';
import 'package:flutter_app/data/training_stats.dart';
import 'package:flutter_test/flutter_test.dart';

SetEntry _set(DateTime d, {bool warmup = false}) =>
    SetEntry(weightKg: 50, reps: 10, isWarmup: warmup, completedAt: d);

SessionExercise _ex(String id, int n, DateTime d) => SessionExercise(
  exerciseId: id,
  sets: [for (var i = 0; i < n; i++) _set(d)],
);

WorkoutSession _s(DateTime d, List<SessionExercise> ex) => WorkoutSession(
  id: d.toIso8601String(),
  startedAt: d,
  endedAt: d.add(const Duration(minutes: 40)),
  exercises: ex,
);

void main() {
  final d = DateTime(2025, 12, 16, 18);
  final day = DateTime(2025, 12, 16);

  test('single body part', () {
    final r = dayMuscleGroups([
      _s(d, [_ex('bench_press', 4, d)]),
    ], kBuiltInById);
    expect(r[day], [MuscleGroup.chest]);
  });

  test('two groups ordered by sets; tiny accessory is dropped', () {
    final r = dayMuscleGroups([
      _s(d, [
        _ex('bench_press', 5, d),
        _ex('squat', 3, d),
        _ex('bench_dips', 1, d), // triceps/chest, 1 set vs 5 -> dropped
      ]),
    ], kBuiltInById);
    expect(r[day]!.first, MuscleGroup.chest);
    expect(r[day]!.length, lessThanOrEqualTo(2));
    expect(r[day], contains(MuscleGroup.legs));
  });

  test('bodyweight work is labelled 自重上半身 / 自重下半身', () {
    final r = dayMuscleGroups([
      _s(d, [_ex('push_up', 3, d), _ex('bodyweight_squat', 3, d)]),
    ], kBuiltInById);
    expect(r[day], [MuscleGroup.bwUpper, MuscleGroup.bwLower]);
    expect(MuscleGroup.bwUpper.ja, '自重上半身');
    expect(MuscleGroup.bwLower.ja, '自重下半身');
    // Weighted lifts keep the normal labels; abs stay core.
    expect(Muscle.chest.groupFor(bodyweight: false), MuscleGroup.chest);
    expect(Muscle.abs.groupFor(bodyweight: true), MuscleGroup.core);
  });

  test('unknown exercise and in-progress sessions are ignored', () {
    final r = dayMuscleGroups([
      _s(d, [_ex('nope', 3, d)]),
      WorkoutSession(
        id: 'x',
        startedAt: DateTime(2025, 12, 17, 9),
        exercises: [_ex('squat', 3, d)],
      ),
    ], kBuiltInById);
    expect(r, isEmpty);
  });

  test('arms and legs merge sub-muscles', () {
    expect(Muscle.biceps.group, MuscleGroup.arms);
    expect(Muscle.triceps.group, MuscleGroup.arms);
    expect(Muscle.hamstrings.group, MuscleGroup.legs);
    expect(Muscle.abs.group, MuscleGroup.core);
  });
}
