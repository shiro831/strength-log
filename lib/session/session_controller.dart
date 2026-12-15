import 'package:flutter/foundation.dart';

import '../data/app_database.dart';
import '../data/models/routine.dart';
import '../data/models/taxonomy.dart';
import '../data/models/workout_session.dart';
import '../data/strength_calc.dart';

/// Result of logging a set.
class LogResult {
  final SetEntry entry;

  /// Records broken by this set: 'rep' (heaviest at that rep count) and/or
  /// 'e1rm' (best estimated 1RM). Empty for warm-ups and first-ever lifts.
  final List<String> records;
  const LogResult(this.entry, this.records);
}

/// Owns the in-progress workout. Every mutation is persisted immediately, so
/// an app kill or page reload loses nothing.
///
/// The rest timer is derived from timestamps (never from a ticking counter),
/// so it stays correct when the tab is throttled in the background and can be
/// rebuilt after a restart from the last logged set.
class SessionController extends ChangeNotifier {
  SessionController(this.db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    _restore();
  }

  final AppDatabase db;
  final DateTime Function() _clock;

  WorkoutSession? _session;
  List<WorkoutSession> _history = const []; // finished sessions, newest first

  DateTime? _restEndsAt;
  int _restTotalSec = 0;
  String? _restExerciseId;
  bool _restIsWarmup = false;

  final List<({String exerciseId, List<String> records})> _records = [];

  DateTime get now => _clock();

  WorkoutSession? get session => _session;
  bool get hasActive => _session != null;

  /// Records broken so far in the current session (in memory only).
  int get recordCount => _records.fold(0, (n, r) => n + r.records.length);
  List<({String exerciseId, List<String> records})> get recordsBroken =>
      List.unmodifiable(_records);

  void _restore() {
    _history = db.finishedSessions();
    _session = db.activeSession();
    _restEndsAt = null;
    final s = _session;
    if (s == null) return;

    // Rebuild the rest countdown from the most recent set, if it is still
    // running (or recently over).
    SetEntry? latest;
    String? latestExercise;
    for (final e in s.exercises) {
      for (final set in e.sets) {
        if (latest == null || set.completedAt.isAfter(latest.completedAt)) {
          latest = set;
          latestExercise = e.exerciseId;
        }
      }
    }
    final planned = latest?.plannedRestSec;
    if (latest != null && planned != null && planned > 0) {
      final end = latest.completedAt.add(Duration(seconds: planned));
      // Only restore if it ended less than 10 minutes ago; older than that is
      // not a meaningful "overtime" indicator.
      if (end.isAfter(now.subtract(const Duration(minutes: 10)))) {
        _restEndsAt = end;
        _restTotalSec = planned;
        _restExerciseId = latestExercise;
        _restIsWarmup = latest.isWarmup;
      }
    }
  }

  /// Re-reads finished sessions after history was edited or imported, without
  /// touching the in-progress session or its rest timer.
  void refreshHistory() {
    _history = db.finishedSessions();
    notifyListeners();
  }

  /// Re-reads persisted state (used by tests and after backup import).
  void reload() {
    _restore();
    notifyListeners();
  }

  // ---------------------------------------------------------------- session

  /// Starts a session, or returns the one already in progress.
  Future<WorkoutSession> start({String? routineId}) async {
    final existing = _session;
    if (existing != null) return existing;
    _history = db.finishedSessions();
    final s = WorkoutSession(id: newId(), startedAt: now, routineId: routineId);
    _session = s;
    _records.clear();
    _clearRest();
    await db.saveSession(s);
    notifyListeners();
    return s;
  }

  /// Starts a session pre-filled with the exercises of [routine]. If a session
  /// is already in progress it is returned untouched (nothing is overwritten).
  Future<WorkoutSession> startFromRoutine(Routine routine) async {
    final existing = _session;
    if (existing != null) return existing;
    _history = db.finishedSessions();
    final s = WorkoutSession(
      id: newId(),
      startedAt: now,
      routineId: routine.id,
      exercises: [
        for (final i in routine.items)
          SessionExercise(exerciseId: i.exerciseId),
      ],
    );
    _session = s;
    _records.clear();
    _clearRest();
    await db.saveSession(s);
    notifyListeners();
    return s;
  }

  /// Routine target for [exerciseId] in the current session, if it was
  /// started from a routine that still exists and still contains it.
  RoutineItem? targetFor(String exerciseId) {
    final rid = _session?.routineId;
    if (rid == null) return null;
    for (final r in db.allRoutines()) {
      if (r.id != rid) continue;
      for (final i in r.items) {
        if (i.exerciseId == exerciseId) return i;
      }
    }
    return null;
  }

  Duration elapsed([DateTime? at]) =>
      _session?.duration(now: at ?? now) ?? Duration.zero;

  /// Updates the screen first, then persists. The returned future completes
  /// once the write is durable, but the UI never waits on disk between taps.
  Future<void> _save(WorkoutSession s) async {
    _session = s;
    notifyListeners();
    await db.saveSession(s);
  }

  // -------------------------------------------------------------- exercises

  Future<void> addExercise(String exerciseId) async {
    final s = _session;
    if (s == null) return;
    await _save(
      s.copyWith(
        exercises: [
          ...s.exercises,
          SessionExercise(exerciseId: exerciseId),
        ],
      ),
    );
  }

  Future<void> removeExercise(int index) async {
    final s = _session;
    if (s == null || index < 0 || index >= s.exercises.length) return;
    final list = [...s.exercises]..removeAt(index);
    await _save(s.copyWith(exercises: list));
  }

  // ------------------------------------------------------------------- sets

  /// Last finished performance of [exerciseId] (working sets), for hints.
  LastPerformance? lastPerformance(String exerciseId) =>
      StrengthCalc.lastPerformance(exerciseId, _history);

  /// 1RM (best single) for [exerciseId], counting [today]'s logged sets too.
  OneRepMax oneRepMax(String exerciseId, Iterable<SetEntry> today) =>
      StrengthCalc.oneRepMax(exerciseId, _history, today);

  /// Best single-set reps without added load in earlier sessions.
  int? bestBodyweightReps(String exerciseId) =>
      StrengthCalc.bestBodyweightReps(exerciseId, _history);

  /// All finished sessions of [exerciseId], oldest first.
  List<LastPerformance> performances(String exerciseId) =>
      StrengthCalc.performances(exerciseId, _history);

  /// Session in which the lifter's best set of [exerciseId] happened.
  LastPerformance? bestPerformance(String exerciseId) =>
      StrengthCalc.bestPerformance(exerciseId, _history);

  /// Pre-fill for the next set of exercise [index]: repeat what the lifter
  /// just did; for the first working set use last session's matching set.
  ({double weightKg, int reps}) suggestNext(int index) {
    final s = _session;
    if (s == null || index < 0 || index >= s.exercises.length) {
      return (weightKg: 0, reps: 8);
    }
    final ex = s.exercises[index];
    final working = ex.workingSets;
    if (working.isNotEmpty) {
      final last = working.last;
      return (weightKg: last.weightKg, reps: last.reps);
    }
    final last = lastPerformance(ex.exerciseId);
    if (last != null && last.sets.isNotEmpty) {
      final i = ex.sets.length.clamp(0, last.sets.length - 1);
      final ref = last.sets[i];
      return (weightKg: ref.weightKg, reps: ref.reps);
    }
    return (weightKg: 0, reps: targetFor(ex.exerciseId)?.repsMin ?? 8);
  }

  Future<LogResult?> logSet(
    int exerciseIndex, {
    required double weightKg,
    required int reps,
    double? rpe,
    bool isWarmup = false,
  }) async {
    final s = _session;
    if (s == null || exerciseIndex < 0 || exerciseIndex >= s.exercises.length) {
      return null;
    }
    if (reps <= 0) return null;
    final ex = s.exercises[exerciseIndex];
    final at = now;

    // A remembered per-exercise override wins; otherwise the routine's target
    // rest; otherwise the library / global default.
    final target = targetFor(ex.exerciseId);
    var rest = db.hasRestOverride(ex.exerciseId) || target == null
        ? db.restSecFor(ex.exerciseId)
        : target.restSec;
    if (isWarmup && rest > 60) rest = 60;

    final entry = SetEntry(
      weightKg: weightKg,
      reps: reps,
      rpe: rpe,
      isWarmup: isWarmup,
      completedAt: at,
      plannedRestSec: rest,
    );

    // Records are judged against finished history, plus earlier sets of this
    // session so a repeated identical set is not flagged twice. A lifter's
    // first-ever session sets no records (nothing to beat yet).
    final records = <String>[];
    if (!isWarmup) {
      final base = StrengthCalc.prs(ex.exerciseId, _history);
      if (base.bestWeightAtReps.isNotEmpty) {
        final pseudo = s.copyWith(endedAt: at);
        final withSession = StrengthCalc.prs(ex.exerciseId, [
          ..._history,
          pseudo,
        ]);
        records.addAll(StrengthCalc.brokenRecords(entry, withSession));
      }
    }

    final list = [...s.exercises];
    list[exerciseIndex] = ex.copyWith(sets: [...ex.sets, entry]);
    _restEndsAt = at.add(Duration(seconds: rest));
    _restTotalSec = rest;
    _restExerciseId = ex.exerciseId;
    _restIsWarmup = isWarmup;
    if (records.isNotEmpty) {
      _records.add((exerciseId: ex.exerciseId, records: records));
    }
    await _save(s.copyWith(exercises: list));
    return LogResult(entry, records);
  }

  Future<void> updateSet(
    int exerciseIndex,
    int setIndex,
    SetEntry updated,
  ) async {
    final s = _session;
    if (s == null || exerciseIndex < 0 || exerciseIndex >= s.exercises.length) {
      return;
    }
    final ex = s.exercises[exerciseIndex];
    if (setIndex < 0 || setIndex >= ex.sets.length) return;
    final sets = [...ex.sets]..[setIndex] = updated;
    final list = [...s.exercises]..[exerciseIndex] = ex.copyWith(sets: sets);
    await _save(s.copyWith(exercises: list));
  }

  Future<void> deleteSet(int exerciseIndex, int setIndex) async {
    final s = _session;
    if (s == null || exerciseIndex < 0 || exerciseIndex >= s.exercises.length) {
      return;
    }
    final ex = s.exercises[exerciseIndex];
    if (setIndex < 0 || setIndex >= ex.sets.length) return;
    final sets = [...ex.sets]..removeAt(setIndex);
    final list = [...s.exercises]..[exerciseIndex] = ex.copyWith(sets: sets);
    await _save(s.copyWith(exercises: list));
  }

  // ------------------------------------------------------------- rest timer

  bool get restActive => _restEndsAt != null;
  int get restTotalSec => _restTotalSec;
  String? get restExerciseId => _restExerciseId;

  /// Seconds left; negative once the rest is over (overtime). Null if none.
  int? restRemainingSec([DateTime? at]) {
    final end = _restEndsAt;
    if (end == null) return null;
    final ms = end.difference(at ?? now).inMilliseconds;
    // ceil so "0:01" shows until the final second has fully elapsed
    return (ms / 1000).ceil();
  }

  /// Shorten/extend the running rest. The new total is remembered as this
  /// exercise's rest length (warm-up rests are not remembered).
  Future<void> adjustRest(int deltaSec) async {
    final end = _restEndsAt;
    if (end == null) return;
    var total = _restTotalSec + deltaSec;
    if (total < 5) total = 5;
    final applied = total - _restTotalSec;
    _restEndsAt = end.add(Duration(seconds: applied));
    _restTotalSec = total;
    notifyListeners(); // update the countdown first; never wait on disk
    final id = _restExerciseId;
    if (id != null && !_restIsWarmup) {
      await db.setRestOverride(id, total);
    }
  }

  void skipRest() {
    if (_restEndsAt == null) return;
    _clearRest();
    notifyListeners();
  }

  void _clearRest() {
    _restEndsAt = null;
    _restTotalSec = 0;
    _restExerciseId = null;
    _restIsWarmup = false;
  }

  // ----------------------------------------------------------------- finish

  /// Ends the session. A session with no sets is discarded instead of saved,
  /// and null is returned.
  Future<WorkoutSession?> finish() async {
    final s = _session;
    if (s == null) return null;
    if (s.totalSets == 0) {
      await discard();
      return null;
    }
    // Drop exercises that never got a set, they are just clutter in history.
    final kept = s.exercises.where((e) => e.sets.isNotEmpty).toList();
    final done = s.copyWith(endedAt: now, exercises: kept);
    await db.saveSession(done);
    _session = null;
    _clearRest();
    _history = db.finishedSessions();
    notifyListeners();
    return done;
  }

  Future<void> discard() async {
    final s = _session;
    if (s == null) return;
    await db.deleteSession(s.id);
    _session = null;
    _clearRest();
    _records.clear();
    notifyListeners();
  }

  /// Records of a finished session are shown once on the summary; clear after.
  void clearRecords() => _records.clear();
}
