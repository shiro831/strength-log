import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import 'exercise_library.dart';
import 'models/app_settings.dart';
import 'models/body_weight_entry.dart';
import 'models/exercise_def.dart';
import 'models/meal.dart';
import 'models/meal_preset.dart';
import 'models/plan.dart';
import 'models/routine.dart';
import 'models/workout_session.dart';

const String kBackupFormat = 'strength-log-backup';
const int kBackupVersion = 1;

class BackupException implements Exception {
  final String message;
  BackupException(this.message);
  @override
  String toString() => message;
}

class ImportSummary {
  final int sessions;
  final int routines;
  final int bodyWeights;
  final int customExercises;
  final int meals;
  final int steps;
  const ImportSummary({
    required this.sessions,
    required this.routines,
    required this.bodyWeights,
    required this.customExercises,
    this.meals = 0,
    this.steps = 0,
  });
}

/// Local persistence. Every record is stored as a JSON string in its own Hive
/// box, so the schema can evolve without generated adapters. The legacy boxes
/// from the first version of the app are never read or written here.
///
/// Hive must already be initialised (Hive.initFlutter() in the app,
/// Hive.init(path) in tests) before calling [open].
class AppDatabase extends ChangeNotifier {
  AppDatabase._(
    this._sessions,
    this._routines,
    this._bodyWeights,
    this._custom,
    this._rest,
    this._kv,
    this._meals,
  );

  static const sessionsBoxName = 'v2_sessions';
  static const routinesBoxName = 'v2_routines';
  static const bodyWeightBoxName = 'v2_body_weight';
  static const customExercisesBoxName = 'v2_custom_exercises';
  static const restOverridesBoxName = 'v2_rest_overrides';
  static const kvBoxName = 'v2_kv';
  static const mealsBoxName = 'v2_meals';

  final Box<String> _sessions;
  final Box<String> _routines;
  final Box<String> _bodyWeights;
  final Box<String> _custom;
  final Box<int> _rest;
  final Box<String> _kv;
  final Box<String> _meals;

  static Future<AppDatabase> open() async => AppDatabase._(
    await Hive.openBox<String>(sessionsBoxName),
    await Hive.openBox<String>(routinesBoxName),
    await Hive.openBox<String>(bodyWeightBoxName),
    await Hive.openBox<String>(customExercisesBoxName),
    await Hive.openBox<int>(restOverridesBoxName),
    await Hive.openBox<String>(kvBoxName),
    await Hive.openBox<String>(mealsBoxName),
  );

  // ---------------------------------------------------------------- helpers

  /// Decodes every value, skipping (not crashing on) corrupt entries.
  List<T> _readAll<T>(
    Box<String> box,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    final out = <T>[];
    for (final raw in box.values) {
      try {
        out.add(fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map)));
      } catch (e) {
        if (kDebugMode) debugPrint('Skipped corrupt record: $e');
      }
    }
    return out;
  }

  // --------------------------------------------------------------- settings

  AppSettings get settings {
    final raw = _kv.get('settings');
    if (raw == null) return const AppSettings();
    try {
      return AppSettings.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> saveSettings(AppSettings s) async {
    await _kv.put('settings', jsonEncode(s.toJson()));
    notifyListeners();
  }

  // --------------------------------------------------------------- sessions

  /// All sessions, newest first.
  List<WorkoutSession> allSessions() {
    final list = _readAll(_sessions, WorkoutSession.fromJson)
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return list;
  }

  List<WorkoutSession> finishedSessions() =>
      allSessions().where((s) => !s.isInProgress).toList();

  WorkoutSession? getSession(String id) {
    final raw = _sessions.get(id);
    if (raw == null) return null;
    try {
      return WorkoutSession.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
    } catch (_) {
      return null;
    }
  }

  /// The single unfinished session, if any (survives app restarts).
  WorkoutSession? activeSession() {
    final active = allSessions().where((s) => s.isInProgress).toList();
    return active.isEmpty ? null : active.first;
  }

  Future<void> saveSession(WorkoutSession s) async {
    await _sessions.put(s.id, jsonEncode(s.toJson()));
    notifyListeners();
  }

  Future<void> deleteSession(String id) async {
    await _sessions.delete(id);
    notifyListeners();
  }

  // --------------------------------------------------------------- routines

  List<Routine> allRoutines() {
    final list = _readAll(_routines, Routine.fromJson)
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  Future<void> saveRoutine(Routine r) async {
    await _routines.put(r.id, jsonEncode(r.toJson()));
    notifyListeners();
  }

  Future<void> deleteRoutine(String id) async {
    await _routines.delete(id);
    notifyListeners();
  }

  // ------------------------------------------------------------ body weight

  /// Newest first.
  List<BodyWeightEntry> allBodyWeights() {
    final list = _readAll(_bodyWeights, BodyWeightEntry.fromJson)
      ..sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  Future<void> saveBodyWeight(BodyWeightEntry e) async {
    await _bodyWeights.put(e.id, jsonEncode(e.toJson()));
    notifyListeners();
  }

  Future<void> deleteBodyWeight(String id) async {
    await _bodyWeights.delete(id);
    notifyListeners();
  }

  // ------------------------------------------------------------------ steps

  static String _dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// Hand-entered daily step counts, keyed by calendar day (time dropped).
  Map<DateTime, int> allSteps() => _parseSteps(_kv.get('steps'));

  static Map<DateTime, int> _parseSteps(Object? raw) {
    final out = <DateTime, int>{};
    try {
      final m = raw is String ? jsonDecode(raw) : raw;
      if (m is Map) {
        m.forEach((k, v) {
          final d = DateTime.tryParse('$k');
          if (d != null && v is num && v > 0) {
            out[DateTime(d.year, d.month, d.day)] = v.toInt();
          }
        });
      }
    } catch (_) {}
    return out;
  }

  int? stepsOn(DateTime day) =>
      allSteps()[DateTime(day.year, day.month, day.day)];

  /// Stores [steps] for [day]; null or 0 removes the entry.
  Future<void> setSteps(DateTime day, int? steps) async {
    final all = allSteps();
    final k = DateTime(day.year, day.month, day.day);
    if (steps == null || steps <= 0) {
      all.remove(k);
    } else {
      all[k] = steps;
    }
    await _writeSteps(all);
    notifyListeners();
  }

  /// Daily step goal, or null when none is set.
  int? get stepsGoal {
    final v = int.tryParse(_kv.get('steps_goal') ?? '');
    return (v == null || v <= 0) ? null : v;
  }

  Future<void> setStepsGoal(int? goal) async {
    if (goal == null || goal <= 0) {
      await _kv.delete('steps_goal');
    } else {
      await _kv.put('steps_goal', '$goal');
    }
    notifyListeners();
  }

  Future<void> _writeSteps(Map<DateTime, int> all) async {
    if (all.isEmpty) {
      await _kv.delete('steps');
      return;
    }
    await _kv.put(
      'steps',
      jsonEncode({for (final e in all.entries) _dayKey(e.key): e.value}),
    );
  }

  // ------------------------------------------------------------------ meals

  /// Newest first.
  List<Meal> allMeals() {
    final list = _readAll(_meals, Meal.fromJson)
      ..sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  /// Meals on one calendar day, oldest first (the order they were eaten).
  List<Meal> mealsOn(DateTime day) =>
      allMeals()
          .where(
            (m) =>
                m.date.year == day.year &&
                m.date.month == day.month &&
                m.date.day == day.day,
          )
          .toList()
        ..sort((a, b) => a.date.compareTo(b.date));

  Future<void> saveMeal(Meal m) async {
    await _meals.put(m.id, jsonEncode(m.toJson()));
    notifyListeners();
  }

  Future<void> deleteMeal(String id) async {
    await _meals.delete(id);
    notifyListeners();
  }

  // ---------------------------------------------------------- meal presets

  /// "Typical meals" for one-tap logging. Until the user changes the list the
  /// built-in suggestions are returned (nothing is stored for them).
  List<MealPreset> mealPresets() {
    final raw = _kv.get('meal_presets');
    if (raw == null) return defaultMealPresets(settings.isJa);
    try {
      return [
        for (final o in jsonDecode(raw) as List)
          MealPreset.fromJson(Map<String, dynamic>.from(o as Map)),
      ];
    } catch (_) {
      return defaultMealPresets(settings.isJa);
    }
  }

  Future<void> saveMealPresets(List<MealPreset> list) async {
    await _kv.put(
      'meal_presets',
      jsonEncode([for (final p in list) p.toJson()]),
    );
    notifyListeners();
  }

  // ------------------------------------------------------------ plan / goal

  TrainingPlan? get trainingPlan {
    final raw = _kv.get('training_plan');
    if (raw == null) return null;
    try {
      return TrainingPlan.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveTrainingPlan(TrainingPlan p) async {
    await _kv.put('training_plan', jsonEncode(p.toJson()));
    notifyListeners();
  }

  /// Proposed training days that the user accepted (shown on the calendar).
  List<PlannedDay> plannedDays() {
    final raw = _kv.get('planned_days');
    if (raw == null) return const [];
    try {
      return [
        for (final o in jsonDecode(raw) as List)
          if (PlannedDay.tryParse(o) != null) PlannedDay.tryParse(o)!,
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> savePlannedDays(List<PlannedDay> days) async {
    if (days.isEmpty) {
      await _kv.delete('planned_days');
    } else {
      await _kv.put(
        'planned_days',
        jsonEncode([for (final d in days) d.toJson()]),
      );
    }
    notifyListeners();
  }

  NutritionGoal? get nutritionGoal {
    final raw = _kv.get('nutrition_goal');
    if (raw == null) return null;
    try {
      return NutritionGoal.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveNutritionGoal(NutritionGoal? g) async {
    if (g == null) {
      await _kv.delete('nutrition_goal');
    } else {
      await _kv.put('nutrition_goal', jsonEncode(g.toJson()));
    }
    notifyListeners();
  }

  /// Last AI coach report (device only, not part of backups).
  String? get coachReport => _kv.get('coach_report');

  Future<void> saveCoachReport(String? json) async {
    json == null
        ? await _kv.delete('coach_report')
        : await _kv.put('coach_report', json);
    notifyListeners();
  }

  // ------------------------------------------------------------------ AI key
  //
  // The OpenAI key lives only in this browser's storage. It is deliberately
  // NOT part of [exportBackup] / settings, so a shared or uploaded backup can
  // never leak it.

  static const defaultOpenAiModel = 'gpt-4.1-mini';

  String? get openAiKey {
    final k = _kv.get('openai_key');
    return (k == null || k.trim().isEmpty) ? null : k.trim();
  }

  String get openAiModel {
    final m = _kv.get('openai_model');
    return (m == null || m.trim().isEmpty) ? defaultOpenAiModel : m.trim();
  }

  Future<void> saveOpenAi({String? key, String? model}) async {
    if (key != null) {
      key.trim().isEmpty
          ? await _kv.delete('openai_key')
          : await _kv.put('openai_key', key.trim());
    }
    if (model != null) {
      model.trim().isEmpty
          ? await _kv.delete('openai_model')
          : await _kv.put('openai_model', model.trim());
    }
    notifyListeners();
  }

  // -------------------------------------------------------------- exercises

  List<ExerciseDef> customExercises() =>
      _readAll(_custom, ExerciseDef.fromJson);

  Future<void> saveCustomExercise(ExerciseDef e) async {
    await _custom.put(e.id, jsonEncode(e.toJson()));
    notifyListeners();
  }

  /// Removes a custom exercise. Past sessions keep their sets (they only lose
  /// the nice name), so callers should check [exerciseUsage] first.
  Future<void> deleteCustomExercise(String id) async {
    await _custom.delete(id);
    await _rest.delete(id);
    notifyListeners();
  }

  /// Number of finished and running sessions plus routines that use [id].
  ({int sessions, int routines}) exerciseUsage(String id) => (
    sessions: allSessions()
        .where((s) => s.exercises.any((e) => e.exerciseId == id))
        .length,
    routines: allRoutines()
        .where((r) => r.items.any((i) => i.exerciseId == id))
        .length,
  );

  /// Built-in + custom, with remembered rest overrides applied.
  Map<String, ExerciseDef> exerciseMap() {
    final map = <String, ExerciseDef>{...kBuiltInById};
    for (final c in customExercises()) {
      map[c.id] = c;
    }
    return {
      for (final e in map.entries)
        e.key: _rest.containsKey(e.key)
            ? e.value.copyWith(defaultRestSec: _rest.get(e.key))
            : e.value,
    };
  }

  bool hasRestOverride(String exerciseId) => _rest.containsKey(exerciseId);

  /// Rest used for [exerciseId]: remembered override, else the library
  /// default, else the global default from settings.
  int restSecFor(String exerciseId) {
    final override = _rest.get(exerciseId);
    if (override != null) return override;
    return kBuiltInById[exerciseId]?.defaultRestSec ??
        _readCustom(exerciseId)?.defaultRestSec ??
        settings.defaultRestSec;
  }

  ExerciseDef? _readCustom(String id) {
    final raw = _custom.get(id);
    if (raw == null) return null;
    try {
      return ExerciseDef.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
    } catch (_) {
      return null;
    }
  }

  /// Remember the rest length the user last chose for this exercise.
  Future<void> setRestOverride(String exerciseId, int seconds) async {
    await _rest.put(exerciseId, seconds);
    notifyListeners();
  }

  // ------------------------------------------------------------- meta flags

  bool getFlag(String key) => _kv.get('flag:$key') == '1';
  Future<void> setFlag(String key, bool value) =>
      _kv.put('flag:$key', value ? '1' : '0');

  // ----------------------------------------------------------------- backup

  /// Full backup as a JSON string (pretty-printed so it is diff-able).
  String exportBackup({DateTime? now}) {
    final data = <String, dynamic>{
      'format': kBackupFormat,
      'version': kBackupVersion,
      'exportedAt': (now ?? DateTime.now()).toIso8601String(),
      'settings': settings.toJson(),
      'sessions': allSessions().map((s) => s.toJson()).toList(),
      'routines': allRoutines().map((r) => r.toJson()).toList(),
      'bodyWeights': allBodyWeights().map((b) => b.toJson()).toList(),
      'customExercises': customExercises().map((e) => e.toJson()).toList(),
      'restOverrides': {for (final k in _rest.keys) k as String: _rest.get(k)},
      'meals': allMeals().map((m) => m.toJson()).toList(),
      'steps': {for (final e in allSteps().entries) _dayKey(e.key): e.value},
      if (stepsGoal != null) 'stepsGoal': stepsGoal,
      'mealPresets': mealPresets().map((p) => p.toJson()).toList(),
      'plan': {
        if (trainingPlan != null) 'training': trainingPlan!.toJson(),
        'planned': [for (final d in plannedDays()) d.toJson()],
        if (nutritionGoal != null) 'nutrition': nutritionGoal!.toJson(),
      },
    };
    return const JsonEncoder.withIndent('  ').convert(data);
  }

  /// Validates and imports a backup.
  ///
  /// The whole file is parsed into models BEFORE anything is written, so a
  /// malformed file never leaves the database half-imported.
  /// [replace] = true wipes current data first; false merges by id (the
  /// imported record wins on conflict).
  Future<ImportSummary> importBackup(
    String json, {
    bool replace = false,
  }) async {
    final Map<String, dynamic> root;
    try {
      // Tolerate a UTF-8 BOM / stray whitespace added by editors or sharing.
      final cleaned = json.replaceFirst(RegExp(r'^[\uFEFF\s]+'), '');
      root = Map<String, dynamic>.from(jsonDecode(cleaned) as Map);
    } catch (_) {
      throw BackupException('Not a valid backup file (invalid JSON).');
    }
    if (root['format'] != kBackupFormat) {
      throw BackupException('Not a strength-log backup file.');
    }
    final version = (root['version'] as num?)?.toInt() ?? 0;
    if (version < 1 || version > kBackupVersion) {
      throw BackupException(
        'Unsupported backup version ($version). Update the app and retry.',
      );
    }

    List<T> parse<T>(String key, T Function(Map<String, dynamic>) f) {
      final list = (root[key] as List?) ?? const [];
      try {
        return [for (final e in list) f(Map<String, dynamic>.from(e as Map))];
      } catch (e) {
        throw BackupException('Backup is corrupt in "$key": $e');
      }
    }

    final sessions = parse('sessions', WorkoutSession.fromJson);
    final routines = parse('routines', Routine.fromJson);
    final weights = parse('bodyWeights', BodyWeightEntry.fromJson);
    final custom = parse('customExercises', ExerciseDef.fromJson);
    final meals = parse('meals', Meal.fromJson); // absent in older backups
    final presets = root['mealPresets'] is List
        ? parse('mealPresets', MealPreset.fromJson)
        : null;
    AppSettings? newSettings;
    if (root['settings'] is Map) {
      try {
        newSettings = AppSettings.fromJson(
          Map<String, dynamic>.from(root['settings'] as Map),
        );
      } catch (e) {
        throw BackupException('Backup is corrupt in "settings": $e');
      }
    }
    final steps = root['steps'] is Map
        ? _parseSteps(root['steps'])
        : null; // absent in older backups
    final goalRaw = root['stepsGoal'];
    final stepsGoalIn = goalRaw is num && goalRaw > 0 ? goalRaw.toInt() : null;
    final rest = <String, int>{};
    final restRaw = root['restOverrides'];
    if (restRaw is Map) {
      restRaw.forEach((k, v) {
        if (v is num) rest[k as String] = v.toInt();
      });
    }

    TrainingPlan? newPlan;
    NutritionGoal? newGoal;
    List<PlannedDay>? newPlanned;
    final planRaw = root['plan'];
    if (planRaw is Map) {
      try {
        if (planRaw['training'] is Map) {
          newPlan = TrainingPlan.fromJson(
            Map<String, dynamic>.from(planRaw['training'] as Map),
          );
        }
        if (planRaw['nutrition'] is Map) {
          newGoal = NutritionGoal.fromJson(
            Map<String, dynamic>.from(planRaw['nutrition'] as Map),
          );
        }
        if (planRaw['planned'] is List) {
          newPlanned = [
            for (final o in planRaw['planned'] as List)
              if (PlannedDay.tryParse(o) != null) PlannedDay.tryParse(o)!,
          ];
        }
      } catch (e) {
        throw BackupException('Backup is corrupt in "plan": $e');
      }
    }

    // Everything parsed - now write.
    if (replace) {
      await _sessions.clear();
      await _routines.clear();
      await _bodyWeights.clear();
      await _custom.clear();
      await _rest.clear();
      await _meals.clear();
    }
    await _sessions.putAll({
      for (final s in sessions) s.id: jsonEncode(s.toJson()),
    });
    await _routines.putAll({
      for (final r in routines) r.id: jsonEncode(r.toJson()),
    });
    await _bodyWeights.putAll({
      for (final b in weights) b.id: jsonEncode(b.toJson()),
    });
    await _custom.putAll({
      for (final e in custom) e.id: jsonEncode(e.toJson()),
    });
    await _rest.putAll(rest);
    await _meals.putAll({for (final m in meals) m.id: jsonEncode(m.toJson())});
    if (steps != null) {
      await _writeSteps(replace ? steps : {...allSteps(), ...steps});
    } else if (replace) {
      await _kv.delete('steps');
    }
    if (stepsGoalIn != null) {
      await _kv.put('steps_goal', '$stepsGoalIn');
    } else if (replace) {
      await _kv.delete('steps_goal');
    }
    if (newSettings != null && replace) await saveSettings(newSettings);
    if (presets != null) {
      final byId = replace
          ? <String, MealPreset>{}
          : {for (final p in mealPresets()) p.id: p};
      for (final p in presets) {
        byId[p.id] = p;
      }
      await _kv.put(
        'meal_presets',
        jsonEncode([for (final p in byId.values) p.toJson()]),
      );
    } else if (replace) {
      await _kv.delete('meal_presets');
    }
    if (replace) {
      await _kv.delete('training_plan');
      await _kv.delete('planned_days');
      await _kv.delete('nutrition_goal');
    }
    if (newPlan != null) {
      await _kv.put('training_plan', jsonEncode(newPlan.toJson()));
    }
    if (newGoal != null) {
      await _kv.put('nutrition_goal', jsonEncode(newGoal.toJson()));
    }
    if (newPlanned != null && newPlanned.isNotEmpty) {
      await _kv.put(
        'planned_days',
        jsonEncode([for (final d in newPlanned) d.toJson()]),
      );
    }
    notifyListeners();

    return ImportSummary(
      sessions: sessions.length,
      routines: routines.length,
      bodyWeights: weights.length,
      customExercises: custom.length,
      meals: meals.length,
      steps: steps?.length ?? 0,
    );
  }

  /// Wipes all v2 data (legacy boxes untouched). Used by tests / reset.
  Future<void> clearAll() async {
    await _sessions.clear();
    await _routines.clear();
    await _bodyWeights.clear();
    await _custom.clear();
    await _rest.clear();
    await _meals.clear();
    await _kv.clear();
    notifyListeners();
  }
}
