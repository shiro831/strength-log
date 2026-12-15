import 'models/routine.dart';
import 'models/workout_session.dart';

/// One suggested routine. Exercise ids must exist in the built-in library.
class RoutinePreset {
  final String id;
  final String nameJa;
  final String nameEn;
  final String descJa;
  final String descEn;
  final List<RoutineItem> items;

  const RoutinePreset({
    required this.id,
    required this.nameJa,
    required this.nameEn,
    required this.descJa,
    required this.descEn,
    required this.items,
  });

  String name(bool ja) => ja ? nameJa : nameEn;
  String desc(bool ja) => ja ? descJa : descEn;
}

const List<RoutinePreset> kRoutinePresets = [
  RoutinePreset(
    id: 'preset_chest',
    nameJa: '胸の日',
    nameEn: 'Chest day',
    descJa: 'ベンチプレス中心。上部・ストレッチ・仕上げまで',
    descEn: 'Bench-focused: upper chest, stretch and finisher',
    items: [
      RoutineItem(
        exerciseId: 'bench_press',
        targetSets: 4,
        repsMin: 5,
        repsMax: 8,
      ),
      RoutineItem(
        exerciseId: 'incline_db_press',
        targetSets: 3,
        repsMin: 8,
        repsMax: 12,
      ),
      RoutineItem(
        exerciseId: 'db_fly',
        targetSets: 3,
        repsMin: 10,
        repsMax: 15,
      ),
      RoutineItem(
        exerciseId: 'cable_crossover',
        targetSets: 3,
        repsMin: 12,
        repsMax: 15,
      ),
    ],
  ),
  RoutinePreset(
    id: 'preset_shoulders',
    nameJa: '肩の日',
    nameEn: 'Shoulder day',
    descJa: 'プレスで重さ、レイズで三角筋の横と後ろ',
    descEn: 'Heavy press, then side and rear delts',
    items: [
      RoutineItem(
        exerciseId: 'overhead_press',
        targetSets: 4,
        repsMin: 5,
        repsMax: 8,
      ),
      RoutineItem(
        exerciseId: 'db_shoulder_press',
        targetSets: 3,
        repsMin: 8,
        repsMax: 12,
      ),
      RoutineItem(
        exerciseId: 'lateral_raise',
        targetSets: 4,
        repsMin: 12,
        repsMax: 15,
      ),
      RoutineItem(
        exerciseId: 'rear_delt_fly',
        targetSets: 3,
        repsMin: 12,
        repsMax: 15,
      ),
      RoutineItem(
        exerciseId: 'face_pull',
        targetSets: 3,
        repsMin: 12,
        repsMax: 20,
      ),
    ],
  ),
  RoutinePreset(
    id: 'preset_legs',
    nameJa: '脚の日',
    nameEn: 'Leg day',
    descJa: 'スクワットから、ハムとふくらはぎまで',
    descEn: 'Squat first, then hamstrings and calves',
    items: [
      RoutineItem(exerciseId: 'squat', targetSets: 4, repsMin: 5, repsMax: 8),
      RoutineItem(
        exerciseId: 'romanian_deadlift',
        targetSets: 3,
        repsMin: 8,
        repsMax: 10,
      ),
      RoutineItem(
        exerciseId: 'leg_press',
        targetSets: 3,
        repsMin: 10,
        repsMax: 15,
      ),
      RoutineItem(
        exerciseId: 'leg_curl',
        targetSets: 3,
        repsMin: 10,
        repsMax: 15,
      ),
      RoutineItem(
        exerciseId: 'standing_calf_raise',
        targetSets: 4,
        repsMin: 12,
        repsMax: 20,
      ),
    ],
  ),
  RoutinePreset(
    id: 'preset_core',
    nameJa: 'コアの日',
    nameEn: 'Core day',
    descJa: '腹筋とねじり、体幹の安定まで',
    descEn: 'Abs, rotation and trunk stability',
    items: [
      RoutineItem(
        exerciseId: 'hanging_leg_raise',
        targetSets: 3,
        repsMin: 8,
        repsMax: 12,
      ),
      RoutineItem(
        exerciseId: 'cable_crunch',
        targetSets: 3,
        repsMin: 10,
        repsMax: 15,
      ),
      RoutineItem(
        exerciseId: 'ab_wheel',
        targetSets: 3,
        repsMin: 8,
        repsMax: 12,
      ),
      RoutineItem(
        exerciseId: 'russian_twist',
        targetSets: 3,
        repsMin: 15,
        repsMax: 20,
      ),
      RoutineItem(exerciseId: 'plank', targetSets: 3, repsMin: 1, repsMax: 1),
    ],
  ),
  RoutinePreset(
    id: 'preset_arms',
    nameJa: '腕の日',
    nameEn: 'Arm day',
    descJa: '二頭と三頭を交互に。ペアで追い込む',
    descEn: 'Biceps and triceps, alternating',
    items: [
      RoutineItem(
        exerciseId: 'close_grip_bench',
        targetSets: 3,
        repsMin: 6,
        repsMax: 10,
      ),
      RoutineItem(
        exerciseId: 'barbell_curl',
        targetSets: 3,
        repsMin: 8,
        repsMax: 12,
      ),
      RoutineItem(
        exerciseId: 'skull_crusher',
        targetSets: 3,
        repsMin: 8,
        repsMax: 12,
      ),
      RoutineItem(
        exerciseId: 'hammer_curl',
        targetSets: 3,
        repsMin: 10,
        repsMax: 12,
      ),
      RoutineItem(
        exerciseId: 'triceps_pushdown',
        targetSets: 3,
        repsMin: 10,
        repsMax: 15,
      ),
    ],
  ),
  RoutinePreset(
    id: 'preset_bw_upper',
    nameJa: '自重・上半身（器具なし）',
    nameEn: 'Bodyweight upper (no equipment)',
    descJa: 'ホテルの部屋でOK。椅子があれば足上げ腕立てとディップスも',
    descEn: 'Hotel-room friendly. A chair adds feet-up push-ups and dips',
    items: [
      RoutineItem(
        exerciseId: 'push_up',
        targetSets: 3,
        repsMin: 10,
        repsMax: 20,
      ),
      RoutineItem(
        exerciseId: 'decline_push_up',
        targetSets: 3,
        repsMin: 8,
        repsMax: 15,
      ),
      RoutineItem(
        exerciseId: 'pike_push_up',
        targetSets: 3,
        repsMin: 6,
        repsMax: 12,
      ),
      RoutineItem(
        exerciseId: 'diamond_push_up',
        targetSets: 3,
        repsMin: 6,
        repsMax: 12,
      ),
      RoutineItem(
        exerciseId: 'bench_dips',
        targetSets: 3,
        repsMin: 10,
        repsMax: 15,
      ),
      RoutineItem(
        exerciseId: 'superman',
        targetSets: 3,
        repsMin: 12,
        repsMax: 20,
      ),
    ],
  ),
  RoutinePreset(
    id: 'preset_bw_lower',
    nameJa: '自重・下半身（器具なし）',
    nameEn: 'Bodyweight lower (no equipment)',
    descJa: 'ホテルの部屋でOK。椅子があれば片脚スクワットも',
    descEn: 'Hotel-room friendly. A chair adds split squats',
    items: [
      RoutineItem(
        exerciseId: 'bodyweight_squat',
        targetSets: 3,
        repsMin: 15,
        repsMax: 25,
      ),
      RoutineItem(
        exerciseId: 'reverse_lunge',
        targetSets: 3,
        repsMin: 10,
        repsMax: 15,
      ),
      RoutineItem(
        exerciseId: 'chair_split_squat',
        targetSets: 3,
        repsMin: 8,
        repsMax: 12,
      ),
      RoutineItem(
        exerciseId: 'single_leg_rdl',
        targetSets: 3,
        repsMin: 8,
        repsMax: 12,
      ),
      RoutineItem(
        exerciseId: 'single_leg_glute_bridge',
        targetSets: 3,
        repsMin: 10,
        repsMax: 15,
      ),
      RoutineItem(
        exerciseId: 'bodyweight_calf_raise',
        targetSets: 3,
        repsMin: 15,
        repsMax: 25,
      ),
    ],
  ),
];

/// Builds routine items from what was actually done in [session].
/// Sets = number of working sets (at least 1); reps range = min..max of the
/// working sets; rest = [restFor] (the user's remembered rest per exercise).
List<RoutineItem> routineItemsFromSession(
  WorkoutSession session,
  int Function(String exerciseId) restFor,
) {
  final items = <RoutineItem>[];
  for (final e in session.exercises) {
    var sets = e.workingSets;
    if (sets.isEmpty) sets = e.sets;
    final reps = sets.map((s) => s.reps).where((r) => r > 0).toList()..sort();
    final min = reps.isEmpty ? 8 : reps.first;
    final max = reps.isEmpty ? 12 : reps.last;
    items.add(
      RoutineItem(
        exerciseId: e.exerciseId,
        targetSets: sets.isEmpty ? 3 : sets.length.clamp(1, 20),
        repsMin: min.clamp(1, 100),
        repsMax: max.clamp(1, 100),
        restSec: restFor(e.exerciseId),
      ),
    );
  }
  return items;
}
