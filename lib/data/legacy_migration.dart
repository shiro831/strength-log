import '../models/workout_record.dart' as legacy;
import 'app_database.dart';
import 'models/body_weight_entry.dart';
import 'models/exercise_def.dart';
import 'models/taxonomy.dart';
import 'models/workout_session.dart';

class MigrationResult {
  final int sessionsImported;
  final int nonStrengthSkipped;
  final int bodyWeightsImported;
  final int alreadyPresent;
  const MigrationResult({
    this.sessionsImported = 0,
    this.nonStrengthSkipped = 0,
    this.bodyWeightsImported = 0,
    this.alreadyPresent = 0,
  });
}

const String kMigrationFlag = 'legacy_v1_migrated';

class LegacyMigration {
  LegacyMigration._();

  /// Copies legacy strength sessions and body metrics into the v2 store.
  ///
  /// - The legacy data is only READ; it is never modified or deleted, so it
  ///   acts as a backup.
  /// - Idempotent: each imported session carries `legacyId`, and ids for body
  ///   weights are derived from the legacy id, so running twice adds nothing.
  /// - Cardio / yoga / outdoor sessions are skipped (the app is strength-only).
  static Future<MigrationResult> run(
    AppDatabase db, {
    required List<legacy.WorkoutRecord> workouts,
    required List<legacy.BodyMetrics> metrics,
  }) async {
    final existing = db.allSessions();
    final knownLegacy = {
      for (final s in existing)
        if (s.legacyId != null) s.legacyId!,
    };
    final knownWeights = {for (final b in db.allBodyWeights()) b.id};

    var imported = 0;
    var skipped = 0;
    var already = 0;

    for (final w in workouts) {
      if (w.workoutType.toLowerCase() != 'strength') {
        skipped++;
        continue;
      }
      if (knownLegacy.contains(w.id)) {
        already++;
        continue;
      }
      final session = await _convert(db, w);
      await db.saveSession(session);
      knownLegacy.add(w.id);
      imported++;
    }

    var weights = 0;
    for (final m in metrics) {
      final kg = m.weight;
      if (kg == null || kg <= 0) continue;
      final id = 'legacy_bw_${m.id}';
      if (knownWeights.contains(id)) continue;
      await db.saveBodyWeight(
        BodyWeightEntry(
          id: id,
          date: m.date,
          kg: kg,
          bodyFatPercent: m.bodyFat,
        ),
      );
      knownWeights.add(id);
      weights++;
    }

    await db.setFlag(kMigrationFlag, true);
    return MigrationResult(
      sessionsImported: imported,
      nonStrengthSkipped: skipped,
      bodyWeightsImported: weights,
      alreadyPresent: already,
    );
  }

  static Future<WorkoutSession> _convert(
    AppDatabase db,
    legacy.WorkoutRecord w,
  ) async {
    final exercises = <SessionExercise>[];
    var cursor = w.date;
    for (final ex in w.exercises) {
      final id = await _resolveExerciseId(db, ex);
      final sets = <SetEntry>[];
      for (final s in ex.sets) {
        // Legacy sets have no completion time; space them out so ordering
        // is preserved and rest calculation does not see zero gaps.
        cursor = cursor.add(Duration(seconds: s.restSeconds ?? 90));
        sets.add(
          SetEntry(
            weightKg: s.weight ?? 0,
            reps: s.reps,
            completedAt: cursor,
            plannedRestSec: s.restSeconds,
          ),
        );
      }
      exercises.add(SessionExercise(exerciseId: id, sets: sets));
    }

    final minutes = w.durationMinutes < 0 ? 0 : w.durationMinutes;
    return WorkoutSession(
      id: newId(),
      startedAt: w.date,
      endedAt: w.date.add(Duration(minutes: minutes)),
      note: w.notes,
      exercises: exercises,
      legacyId: w.id,
    );
  }

  /// Maps a legacy exercise name onto the library, or creates a custom entry
  /// so no history is dropped.
  static Future<String> _resolveExerciseId(
    AppDatabase db,
    legacy.Exercise ex,
  ) async {
    final name = ex.name.trim();
    final map = db.exerciseMap();
    final lower = name.toLowerCase();
    for (final def in map.values) {
      if (def.nameJa.toLowerCase() == lower ||
          def.nameEn.toLowerCase() == lower ||
          def.aliases.any((a) => a.toLowerCase() == lower)) {
        return def.id;
      }
    }
    final customId = 'custom_legacy_${lower.hashCode.toUnsigned(31)}';
    if (!map.containsKey(customId)) {
      await db.saveCustomExercise(
        ExerciseDef(
          id: customId,
          nameJa: name.isEmpty ? '不明な種目' : name,
          nameEn: name.isEmpty ? 'Unknown exercise' : name,
          primary: _muscleFromLegacy(ex.bodyPart),
          equipment: Equipment.barbell,
          isCustom: true,
        ),
      );
    }
    return customId;
  }

  static Muscle _muscleFromLegacy(String bodyPart) {
    switch (bodyPart.toLowerCase()) {
      case 'chest':
        return Muscle.chest;
      case 'back':
        return Muscle.back;
      case 'legs':
        return Muscle.quads;
      case 'arms':
        return Muscle.biceps;
      case 'core':
        return Muscle.abs;
      default:
        return Muscle.chest;
    }
  }
}

/// Convenience for app startup: runs the migration once, reading the legacy
/// Hive boxes through [StorageService]-independent callbacks.
Future<MigrationResult?> migrateLegacyIfNeeded(
  AppDatabase db, {
  required List<legacy.WorkoutRecord> Function() readWorkouts,
  required List<legacy.BodyMetrics> Function() readMetrics,
}) async {
  if (db.getFlag(kMigrationFlag)) return null;
  List<legacy.WorkoutRecord> workouts;
  List<legacy.BodyMetrics> metrics;
  try {
    workouts = readWorkouts();
    metrics = readMetrics();
  } catch (_) {
    // Legacy boxes unreadable: do not set the flag, so we can retry later.
    return null;
  }
  return LegacyMigration.run(db, workouts: workouts, metrics: metrics);
}
