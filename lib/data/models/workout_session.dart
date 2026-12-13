import 'taxonomy.dart';

/// One completed set. Weight is stored in kilograms. For bodyweight lifts it
/// is the ADDED load (0 = bodyweight, negative = assisted).
class SetEntry {
  final double weightKg;
  final int reps;
  final double? rpe; // 5.0 - 10.0 in 0.5 steps, optional
  final bool isWarmup;
  final DateTime completedAt;
  final int? plannedRestSec;

  const SetEntry({
    required this.weightKg,
    required this.reps,
    this.rpe,
    this.isWarmup = false,
    required this.completedAt,
    this.plannedRestSec,
  });

  double get volume => weightKg * reps;

  SetEntry copyWith({
    double? weightKg,
    int? reps,
    double? rpe,
    bool clearRpe = false,
    bool? isWarmup,
    DateTime? completedAt,
    int? plannedRestSec,
  }) => SetEntry(
    weightKg: weightKg ?? this.weightKg,
    reps: reps ?? this.reps,
    rpe: clearRpe ? null : (rpe ?? this.rpe),
    isWarmup: isWarmup ?? this.isWarmup,
    completedAt: completedAt ?? this.completedAt,
    plannedRestSec: plannedRestSec ?? this.plannedRestSec,
  );

  Map<String, dynamic> toJson() => {
    'weightKg': weightKg,
    'reps': reps,
    'rpe': rpe,
    'isWarmup': isWarmup,
    'completedAt': completedAt.toIso8601String(),
    'plannedRestSec': plannedRestSec,
  };

  factory SetEntry.fromJson(Map<String, dynamic> j) => SetEntry(
    weightKg: (j['weightKg'] as num?)?.toDouble() ?? 0,
    reps: (j['reps'] as num?)?.toInt() ?? 0,
    rpe: (j['rpe'] as num?)?.toDouble(),
    isWarmup: (j['isWarmup'] as bool?) ?? false,
    completedAt: parseDate(j['completedAt']),
    plannedRestSec: (j['plannedRestSec'] as num?)?.toInt(),
  );
}

class SessionExercise {
  final String exerciseId;
  final String note;
  final List<SetEntry> sets;

  const SessionExercise({
    required this.exerciseId,
    this.note = '',
    this.sets = const [],
  });

  SessionExercise copyWith({String? note, List<SetEntry>? sets}) =>
      SessionExercise(
        exerciseId: exerciseId,
        note: note ?? this.note,
        sets: sets ?? this.sets,
      );

  List<SetEntry> get workingSets => sets.where((s) => !s.isWarmup).toList();

  Map<String, dynamic> toJson() => {
    'exerciseId': exerciseId,
    'note': note,
    'sets': sets.map((s) => s.toJson()).toList(),
  };

  factory SessionExercise.fromJson(Map<String, dynamic> j) => SessionExercise(
    exerciseId: j['exerciseId'] as String,
    note: (j['note'] as String?) ?? '',
    sets: ((j['sets'] as List?) ?? const [])
        .map((e) => SetEntry.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
  );
}

class WorkoutSession {
  final String id;
  final DateTime startedAt;
  final DateTime? endedAt; // null while in progress
  final String? routineId;
  final String note;
  final List<SessionExercise> exercises;

  /// Set for sessions created by the legacy migration (idempotency key).
  final String? legacyId;

  const WorkoutSession({
    required this.id,
    required this.startedAt,
    this.endedAt,
    this.routineId,
    this.note = '',
    this.exercises = const [],
    this.legacyId,
  });

  bool get isInProgress => endedAt == null;

  /// Total session time. For an in-progress session pass [now].
  Duration duration({DateTime? now}) =>
      (endedAt ?? now ?? DateTime.now()).difference(startedAt);

  int get totalSets => exercises.fold(0, (n, e) => n + e.sets.length);

  double get totalVolumeKg => exercises.fold(
    0.0,
    (v, e) => v + e.workingSets.fold(0.0, (a, s) => a + s.volume),
  );

  /// Actual rest between consecutive sets (seconds), derived from the gap
  /// between completion times across the whole session in time order.
  /// Gaps longer than [maxGapSec] are treated as a break, not rest.
  List<int> actualRestSeconds({int maxGapSec = 1800}) {
    final all = exercises.expand((e) => e.sets).toList()
      ..sort((a, b) => a.completedAt.compareTo(b.completedAt));
    final out = <int>[];
    for (var i = 1; i < all.length; i++) {
      final gap = all[i].completedAt.difference(all[i - 1].completedAt);
      if (gap.inSeconds > 0 && gap.inSeconds <= maxGapSec) {
        out.add(gap.inSeconds);
      }
    }
    return out;
  }

  WorkoutSession copyWith({
    DateTime? endedAt,
    bool clearEnd = false,
    String? routineId,
    String? note,
    List<SessionExercise>? exercises,
  }) => WorkoutSession(
    id: id,
    startedAt: startedAt,
    endedAt: clearEnd ? null : (endedAt ?? this.endedAt),
    routineId: routineId ?? this.routineId,
    note: note ?? this.note,
    exercises: exercises ?? this.exercises,
    legacyId: legacyId,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'startedAt': startedAt.toIso8601String(),
    'endedAt': endedAt?.toIso8601String(),
    'routineId': routineId,
    'note': note,
    'legacyId': legacyId,
    'exercises': exercises.map((e) => e.toJson()).toList(),
  };

  factory WorkoutSession.fromJson(Map<String, dynamic> j) => WorkoutSession(
    id: j['id'] as String,
    startedAt: parseDate(j['startedAt']),
    endedAt: j['endedAt'] == null ? null : parseDate(j['endedAt']),
    routineId: j['routineId'] as String?,
    note: (j['note'] as String?) ?? '',
    legacyId: j['legacyId'] as String?,
    exercises: ((j['exercises'] as List?) ?? const [])
        .map(
          (e) => SessionExercise.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList(),
  );
}
