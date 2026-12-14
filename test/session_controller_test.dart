import 'dart:io';

import 'package:flutter_app/data/app_database.dart';
import 'package:flutter_app/data/models/routine.dart';
import 'package:flutter_app/data/models/workout_session.dart';
import 'package:flutter_app/session/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  late Directory dir;
  late AppDatabase db;
  late DateTime clock;
  late SessionController c;

  SessionController make() => SessionController(db, clock: () => clock);
  void advance(int sec) => clock = clock.add(Duration(seconds: sec));

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('session_ctrl_test');
    Hive.init(dir.path);
    db = await AppDatabase.open();
    clock = DateTime(2025, 3, 3, 18);
    c = make();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('start is idempotent and persists immediately', () async {
    final a = await c.start();
    final b = await c.start();
    expect(a.id, b.id);
    expect(db.activeSession()!.id, a.id);
    expect(c.hasActive, isTrue);
  });

  test('elapsed time follows the clock', () async {
    await c.start();
    advance(95);
    expect(c.elapsed(), const Duration(seconds: 95));
  });

  test('logging a set persists it and starts the rest timer', () async {
    await c.start();
    await c.addExercise('bench_press');
    advance(30);
    final r = await c.logSet(0, weightKg: 60, reps: 10);
    expect(r, isNotNull);
    expect(db.activeSession()!.exercises.single.sets.length, 1);
    expect(c.restActive, isTrue);
    // bench_press library rest is 120s
    expect(c.restTotalSec, 120);
    expect(c.restRemainingSec(), 120);
    advance(45);
    expect(c.restRemainingSec(), 75);
    advance(100);
    expect(c.restRemainingSec(), -25); // overtime is negative
  });

  test('invalid input is rejected without side effects', () async {
    await c.start();
    await c.addExercise('bench_press');
    expect(await c.logSet(0, weightKg: 60, reps: 0), isNull);
    expect(await c.logSet(5, weightKg: 60, reps: 5), isNull);
    expect(c.session!.totalSets, 0);
    expect(c.restActive, isFalse);
  });

  test('warm-up rest is capped at 60s', () async {
    await c.start();
    await c.addExercise('squat'); // 180s library default
    await c.logSet(0, weightKg: 40, reps: 10, isWarmup: true);
    expect(c.restTotalSec, 60);
    await c.logSet(0, weightKg: 100, reps: 5);
    expect(c.restTotalSec, 180);
  });

  test(
    'adjusting rest is remembered per exercise, warm-ups excluded',
    () async {
      await c.start();
      await c.addExercise('bench_press');
      await c.logSet(0, weightKg: 60, reps: 10);
      await c.adjustRest(30);
      expect(c.restTotalSec, 150);
      expect(c.restRemainingSec(), 150);
      expect(db.restSecFor('bench_press'), 150);

      await c.adjustRest(-1000); // clamps at 5s, no negative rest
      expect(c.restTotalSec, 5);

      await c.logSet(0, weightKg: 40, reps: 10, isWarmup: true);
      await c.adjustRest(15);
      expect(db.restSecFor('bench_press'), 5); // warm-up adjust not stored
    },
  );

  test('skip rest clears the timer', () async {
    await c.start();
    await c.addExercise('bench_press');
    await c.logSet(0, weightKg: 60, reps: 10);
    c.skipRest();
    expect(c.restActive, isFalse);
    expect(c.restRemainingSec(), isNull);
  });

  test('rest timer is rebuilt after a restart from the last set', () async {
    await c.start();
    await c.addExercise('bench_press');
    await c.logSet(0, weightKg: 60, reps: 10);
    advance(50);

    final c2 = make(); // simulated relaunch
    expect(c2.hasActive, isTrue);
    expect(c2.restActive, isTrue);
    expect(c2.restRemainingSec(), 70);
    expect(c2.restExerciseId, 'bench_press');
  });

  test('a very old finished rest is not resurrected after a restart', () async {
    await c.start();
    await c.addExercise('bench_press');
    await c.logSet(0, weightKg: 60, reps: 10);
    advance(3600);
    final c2 = make();
    expect(c2.hasActive, isTrue);
    expect(c2.restActive, isFalse);
  });

  group('suggestions use last finished session', () {
    Future<void> doSession(List<(double, int)> sets) async {
      await c.start();
      await c.addExercise('bench_press');
      for (final s in sets) {
        advance(60);
        await c.logSet(0, weightKg: s.$1, reps: s.$2);
      }
      advance(60);
      await c.finish();
      advance(86400);
    }

    test('first set mirrors the matching set from last time', () async {
      await doSession([(60, 10), (62.5, 8)]);
      await c.start();
      await c.addExercise('bench_press');
      expect(c.suggestNext(0), (weightKg: 60.0, reps: 10));
      advance(30);
      await c.logSet(0, weightKg: 60, reps: 10);
      // after logging, repeat the set just done
      expect(c.suggestNext(0), (weightKg: 60.0, reps: 10));
      final last = c.lastPerformance('bench_press')!;
      expect(last.sets.map((s) => s.weightKg), [60, 62.5]);
    });

    test('no history falls back to a neutral default', () async {
      await c.start();
      await c.addExercise('squat');
      expect(c.suggestNext(0), (weightKg: 0.0, reps: 8));
    });
  });

  group('records', () {
    test('nothing is flagged in the very first session', () async {
      await c.start();
      await c.addExercise('bench_press');
      final r = await c.logSet(0, weightKg: 100, reps: 5);
      expect(r!.records, isEmpty);
      expect(c.recordCount, 0);
    });

    test('a heavier set than history is flagged; warm-ups never are', () async {
      await c.start();
      await c.addExercise('bench_press');
      await c.logSet(0, weightKg: 60, reps: 8);
      advance(60);
      await c.finish();
      advance(86400);

      await c.start();
      await c.addExercise('bench_press');
      final warm = await c.logSet(0, weightKg: 200, reps: 8, isWarmup: true);
      expect(warm!.records, isEmpty);
      final pr = await c.logSet(0, weightKg: 65, reps: 8);
      expect(pr!.records, containsAll(['rep', 'e1rm']));
      expect(c.recordCount, greaterThan(0));
      final same = await c.logSet(0, weightKg: 65, reps: 8);
      expect(same!.records, isEmpty); // equalling this session's own best
    });
  });

  group('finishing', () {
    test('an empty session is discarded, not saved', () async {
      await c.start();
      final done = await c.finish();
      expect(done, isNull);
      expect(c.hasActive, isFalse);
      expect(db.allSessions(), isEmpty);
    });

    test('finish stores end time and drops set-less exercises', () async {
      await c.start();
      await c.addExercise('bench_press');
      await c.addExercise('squat'); // never logged
      advance(60);
      await c.logSet(0, weightKg: 60, reps: 10);
      advance(600);
      final done = await c.finish();
      expect(done!.exercises.length, 1);
      expect(done.isInProgress, isFalse);
      expect(done.duration(), const Duration(seconds: 660));
      expect(db.activeSession(), isNull);
      expect(db.finishedSessions().length, 1);
      expect(c.restActive, isFalse);
    });

    test('discard removes the session entirely', () async {
      await c.start();
      await c.addExercise('bench_press');
      await c.logSet(0, weightKg: 60, reps: 10);
      await c.discard();
      expect(db.allSessions(), isEmpty);
      expect(c.hasActive, isFalse);
    });

    test('after finishing, a new session can start', () async {
      await c.start();
      await c.addExercise('bench_press');
      await c.logSet(0, weightKg: 60, reps: 10);
      await c.finish();
      final next = await c.start();
      expect(next.exercises, isEmpty);
      expect(db.allSessions().length, 2);
    });
  });

  test('edit and delete sets', () async {
    await c.start();
    await c.addExercise('bench_press');
    await c.logSet(0, weightKg: 60, reps: 10);
    await c.logSet(0, weightKg: 60, reps: 9);
    final fixed = c.session!.exercises[0].sets[0].copyWith(weightKg: 62.5);
    await c.updateSet(0, 0, fixed);
    expect(db.activeSession()!.exercises[0].sets[0].weightKg, 62.5);
    await c.deleteSet(0, 1);
    expect(db.activeSession()!.exercises[0].sets.length, 1);
    // out-of-range indices are ignored
    await c.deleteSet(0, 9);
    await c.updateSet(3, 0, fixed);
    await c.removeExercise(7);
    expect(c.session!.exercises.length, 1);
    await c.removeExercise(0);
    expect(c.session!.exercises, isEmpty);
    expect(c.session!.exercises.whereType<SessionExercise>(), isEmpty);
  });

  group('routines', () {
    final routine = Routine(
      id: 'r1',
      name: 'Push',
      updatedAt: DateTime(2025, 1, 1),
      items: const [
        RoutineItem(
          exerciseId: 'bench_press',
          targetSets: 4,
          repsMin: 5,
          repsMax: 8,
          restSec: 150,
        ),
        RoutineItem(exerciseId: 'squat', repsMin: 10, restSec: 200),
      ],
    );

    test(
      'start from routine prefills exercises in order and tags routineId',
      () async {
        await db.saveRoutine(routine);
        final s = await c.startFromRoutine(routine);
        expect(s.routineId, 'r1');
        expect(s.exercises.map((e) => e.exerciseId), ['bench_press', 'squat']);
        expect(db.activeSession()!.exercises.length, 2);
      },
    );

    test('never overwrites a session already in progress', () async {
      await db.saveRoutine(routine);
      final a = await c.start();
      await c.addExercise('deadlift');
      final b = await c.startFromRoutine(routine);
      expect(b.id, a.id);
      expect(c.session!.exercises.map((e) => e.exerciseId), ['deadlift']);
    });

    test(
      'uses routine rest and first-set reps when no history/override',
      () async {
        await db.saveRoutine(routine);
        await c.startFromRoutine(routine);
        expect(c.suggestNext(0).reps, 5);
        await c.logSet(0, weightKg: 60, reps: 5);
        expect(c.restTotalSec, 150);
        expect(c.targetFor('bench_press')!.targetSets, 4);
        expect(c.targetFor('deadlift'), isNull);
      },
    );

    test(
      'remembered per-exercise rest override beats the routine rest',
      () async {
        await db.saveRoutine(routine);
        await db.setRestOverride('bench_press', 75);
        await c.startFromRoutine(routine);
        await c.logSet(0, weightKg: 60, reps: 5);
        expect(c.restTotalSec, 75);
      },
    );

    test('deleting the routine later does not break the session', () async {
      await db.saveRoutine(routine);
      await c.startFromRoutine(routine);
      await db.deleteRoutine('r1');
      expect(c.targetFor('bench_press'), isNull);
      final r = await c.logSet(0, weightKg: 60, reps: 5);
      expect(r, isNotNull);
    });
  });
}
