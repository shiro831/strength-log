import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import 'exercise_library.dart';
import 'models/app_settings.dart';
import 'models/body_weight_entry.dart';
import 'models/exercise_def.dart';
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
  const ImportSummary({
    required this.sessions,
    required this.routines,
    required this.bodyWeights,
    required this.customExercises,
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
  );

  static const sessionsBoxName = 'v2_sessions';
  static const routinesBoxName = 'v2_routines';
  static const bodyWeightBoxName = 'v2_body_weight';
  static const customExercisesBoxName = 'v2_custom_exercises';
  static const restOverridesBoxName = 'v2_rest_overrides';
  static const kvBoxName = 'v2_kv';

  final Box<String> _sessions;
  final Box<String> _routines;
  final Box<String> _bodyWeights;
  final Box<String> _custom;
  final Box<int> _rest;
  final Box<String> _kv;

  static Future<AppDatabase> open() async => AppDatabase._(
    await Hive.openBox<String>(sessionsBoxName),
    await Hive.openBox<String>(routinesBoxName),
    await Hive.openBox<String>(bodyWeightBoxName),
    await Hive.openBox<String>(customExercisesBoxName),
    await Hive.openBox<int>(restOverridesBoxName),
    await Hive.openBox<String>(kvBoxName),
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
    final rest = <String, int>{};
    final restRaw = root['restOverrides'];
    if (restRaw is Map) {
      restRaw.forEach((k, v) {
        if (v is num) rest[k as String] = v.toInt();
      });
    }

    // Everything parsed - now write.
    if (replace) {
      await _sessions.clear();
      await _routines.clear();
      await _bodyWeights.clear();
      await _custom.clear();
      await _rest.clear();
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
    if (newSettings != null && replace) await saveSettings(newSettings);
    notifyListeners();

    return ImportSummary(
      sessions: sessions.length,
      routines: routines.length,
      bodyWeights: weights.length,
      customExercises: custom.length,
    );
  }

  /// Wipes all v2 data (legacy boxes untouched). Used by tests / reset.
  Future<void> clearAll() async {
    await _sessions.clear();
    await _routines.clear();
    await _bodyWeights.clear();
    await _custom.clear();
    await _rest.clear();
    await _kv.clear();
    notifyListeners();
  }
}
