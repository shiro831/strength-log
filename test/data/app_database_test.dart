import 'dart:convert';
import 'dart:io';

import 'package:flutter_app/data/app_database.dart';
import 'package:flutter_app/data/legacy_migration.dart';
import 'package:flutter_app/data/models/app_settings.dart';
import 'package:flutter_app/data/models/body_weight_entry.dart';
import 'package:flutter_app/data/models/routine.dart';
import 'package:flutter_app/data/models/taxonomy.dart';
import 'package:flutter_app/data/models/workout_session.dart';
import 'package:flutter_app/models/workout_record.dart' as legacy;
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

WorkoutSession makeSession(String id, DateTime start, {bool done = true}) =>
    WorkoutSession(
      id: id,
      startedAt: start,
      endedAt: done ? start.add(const Duration(minutes: 50)) : null,
      note: 'n-$id',
      exercises: [
        SessionExercise(
          exerciseId: 'bench_press',
          sets: [
            SetEntry(
              weightKg: 62.5,
              reps: 8,
              rpe: 8.5,
              completedAt: start.add(const Duration(minutes: 2)),
              plannedRestSec: 90,
            ),
            SetEntry(
              weightKg: 20,
              reps: 12,
              isWarmup: true,
              completedAt: start.add(const Duration(minutes: 1)),
            ),
          ],
        ),
      ],
    );

void main() {
  late Directory dir;
  late AppDatabase db;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('strength_db_test');
    Hive.init(dir.path);
    db = await AppDatabase.open();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('session round-trips every field', () async {
    final s = makeSession('s1', DateTime(2025, 1, 15, 10));
    await db.saveSession(s);
    final back = db.getSession('s1')!;
    expect(back.note, 'n-s1');
    expect(back.exercises.single.sets.first.rpe, 8.5);
    expect(back.exercises.single.sets.first.weightKg, 62.5);
    expect(back.exercises.single.sets.last.isWarmup, isTrue);
    expect(back.endedAt, isNotNull);
  });

  test(
    'in-progress session is found as the active one and survives reopen',
    () async {
      await db.saveSession(makeSession('done', DateTime(2025, 1, 1)));
      await db.saveSession(
        makeSession('live', DateTime(2025, 1, 2), done: false),
      );
      expect(db.activeSession()!.id, 'live');
      expect(db.finishedSessions().map((s) => s.id), ['done']);

      // simulate an app kill + relaunch
      await Hive.close();
      Hive.init(dir.path);
      final reopened = await AppDatabase.open();
      expect(reopened.activeSession()!.id, 'live');
      expect(reopened.allSessions().length, 2);
    },
  );

  test('corrupt record is skipped instead of crashing the list', () async {
    await db.saveSession(makeSession('ok', DateTime(2025, 1, 1)));
    await Hive.box<String>(AppDatabase.sessionsBoxName).put('bad', '{not json');
    expect(db.allSessions().map((s) => s.id), ['ok']);
  });

  test('rest: override beats library default beats global default', () async {
    expect(db.restSecFor('bench_press'), 120); // library
    expect(db.restSecFor('nonexistent'), 90); // global default
    await db.saveSettings(const AppSettings(defaultRestSec: 75));
    expect(db.restSecFor('nonexistent'), 75);
    await db.setRestOverride('bench_press', 150);
    expect(db.restSecFor('bench_press'), 150);
    expect(db.exerciseMap()['bench_press']!.defaultRestSec, 150);
  });

  test('settings default to Japanese, kg, 90s and persist changes', () async {
    expect(db.settings.language, 'ja');
    expect(db.settings.unit, WeightUnit.kg);
    expect(db.settings.defaultRestSec, 90);
    await db.saveSettings(
      db.settings.copyWith(unit: WeightUnit.lb, language: 'en'),
    );
    expect(db.settings.unit, WeightUnit.lb);
    expect(db.settings.language, 'en');
  });

  test(
    'settings saved by earlier builds (with alarm keys) still load',
    () async {
      await Hive.box<String>(AppDatabase.kvBoxName).put(
        'settings',
        jsonEncode({
          'unit': 'lb',
          'language': 'en',
          'defaultRestSec': 120,
          'restNotification': true,
          'restSound': false,
          'restVibration': true,
        }),
      );
      expect(db.settings.unit, WeightUnit.lb);
      expect(db.settings.defaultRestSec, 120);
      expect(db.settings.toJson().containsKey('restSound'), isFalse);
    },
  );

  group('backup', () {
    Future<void> seed() async {
      await db.saveSession(makeSession('a', DateTime(2025, 1, 1)));
      await db.saveSession(makeSession('b', DateTime(2025, 1, 8)));
      await db.saveRoutine(
        Routine(
          id: 'r1',
          name: 'Push',
          updatedAt: DateTime(2025, 1, 1),
          items: const [RoutineItem(exerciseId: 'bench_press', restSec: 120)],
        ),
      );
      await db.saveBodyWeight(
        BodyWeightEntry(
          id: 'w1',
          date: DateTime(2025, 1, 1),
          kg: 72.4,
          bodyFatPercent: 15,
        ),
      );
      await db.setRestOverride('squat', 200);
      await db.saveSettings(const AppSettings(unit: WeightUnit.lb));
    }

    test(
      'export then import into a fresh database restores everything',
      () async {
        await seed();
        final json = db.exportBackup();

        await db.clearAll();
        expect(db.allSessions(), isEmpty);

        final summary = await db.importBackup(json, replace: true);
        expect(summary.sessions, 2);
        expect(summary.routines, 1);
        expect(summary.bodyWeights, 1);
        expect(db.allSessions().length, 2);
        expect(db.allRoutines().single.items.single.restSec, 120);
        expect(db.allBodyWeights().single.kg, 72.4);
        expect(db.restSecFor('squat'), 200);
        expect(db.settings.unit, WeightUnit.lb);
      },
    );

    test(
      'merge import keeps existing data and imported wins on conflict',
      () async {
        await seed();
        final json = db.exportBackup();
        await db.saveSession(makeSession('local_only', DateTime(2025, 2, 1)));
        await db.saveSession(
          makeSession('a', DateTime(2025, 1, 1)).copyWith(note: 'edited'),
        );

        await db.importBackup(json); // merge
        final ids = db.allSessions().map((s) => s.id).toSet();
        expect(ids, {'a', 'b', 'local_only'});
        expect(db.getSession('a')!.note, 'n-a'); // imported version won
      },
    );

    test('import tolerates a BOM and surrounding whitespace', () async {
      await seed();
      final json = db.exportBackup();
      await db.clearAll();
      final summary = await db.importBackup(
        '\uFEFF\n  $json  \n',
        replace: true,
      );
      expect(summary.sessions, 2);
    });

    test('rejects bad files and writes NOTHING', () async {
      await seed();
      final before = db.allSessions().length;

      expect(
        () => db.importBackup('not json at all'),
        throwsA(isA<BackupException>()),
      );
      expect(
        () => db.importBackup('{"format":"something-else"}'),
        throwsA(isA<BackupException>()),
      );
      expect(
        () => db.importBackup('{"format":"strength-log-backup","version":99}'),
        throwsA(isA<BackupException>()),
      );

      // valid header but a corrupt session: must fail before any write, even
      // with replace=true (which would otherwise wipe current data first)
      final corrupt = jsonEncode({
        'format': kBackupFormat,
        'version': kBackupVersion,
        'sessions': [
          {'startedAt': '2025-01-01T00:00:00.000'}, // missing required id
        ],
      });
      await expectLater(
        db.importBackup(corrupt, replace: true),
        throwsA(isA<BackupException>()),
      );
      expect(db.allSessions().length, before);
    });
  });

  group('legacy migration', () {
    legacy.WorkoutRecord legacyWorkout(
      String id,
      String type, {
      List<legacy.Exercise>? exercises,
    }) => legacy.WorkoutRecord(
      id: id,
      date: DateTime(2024, 12, 1, 18),
      workoutType: type,
      exercises: exercises ?? [],
      durationMinutes: 45,
      caloriesBurned: 300,
      notes: 'old $id',
    );

    test(
      'imports strength only, is idempotent, never mutates legacy data',
      () async {
        final workouts = [
          legacyWorkout('1', 'strength'),
          legacyWorkout('2', 'cardio'),
          legacyWorkout('3', 'yoga'),
          legacyWorkout(
            '4',
            'strength',
            exercises: [
              legacy.Exercise(
                name: 'ベンチプレス',
                bodyPart: 'chest',
                sets: [
                  legacy.ExerciseSet(setNumber: 1, reps: 10, weight: 60),
                  legacy.ExerciseSet(setNumber: 2, reps: 8, weight: 65),
                ],
              ),
              legacy.Exercise(
                name: 'My Odd Lift',
                bodyPart: 'legs',
                sets: [legacy.ExerciseSet(setNumber: 1, reps: 12)],
              ),
            ],
          ),
        ];
        final metrics = [
          legacy.BodyMetrics(
            id: 'm1',
            date: DateTime(2024, 12, 1),
            weight: 70.5,
          ),
          legacy.BodyMetrics(
            id: 'm2',
            date: DateTime(2024, 12, 2),
          ), // no weight
        ];

        final first = await LegacyMigration.run(
          db,
          workouts: workouts,
          metrics: metrics,
        );
        expect(first.sessionsImported, 2);
        expect(first.nonStrengthSkipped, 2);
        expect(first.bodyWeightsImported, 1);

        final second = await LegacyMigration.run(
          db,
          workouts: workouts,
          metrics: metrics,
        );
        expect(second.sessionsImported, 0);
        expect(second.alreadyPresent, 2);
        expect(second.bodyWeightsImported, 0);
        expect(db.allSessions().length, 2);
        expect(db.allBodyWeights().length, 1);

        // legacy objects untouched
        expect(workouts.length, 4);
        expect(workouts.last.exercises.first.sets.first.weight, 60);

        final withSets = db.allSessions().firstWhere((s) => s.legacyId == '4');
        expect(
          withSets.exercises.first.exerciseId,
          'bench_press',
        ); // name match
        expect(withSets.exercises.first.sets.map((s) => s.weightKg), [60, 65]);
        expect(
          withSets.exercises.last.exerciseId.startsWith('custom_legacy_'),
          isTrue,
        );
        expect(withSets.exercises.last.sets.single.weightKg, 0); // null -> 0
        expect(withSets.duration(), const Duration(minutes: 45));
        expect(withSets.isInProgress, isFalse);
        // custom exercise was created so no history is orphaned
        expect(
          db.exerciseMap().containsKey(withSets.exercises.last.exerciseId),
          isTrue,
        );
      },
    );

    test(
      'migrateLegacyIfNeeded runs once, and retries when legacy unreadable',
      () async {
        var calls = 0;
        final r1 = await migrateLegacyIfNeeded(
          db,
          readWorkouts: () {
            calls++;
            return [legacyWorkout('1', 'strength')];
          },
          readMetrics: () => [],
        );
        expect(r1!.sessionsImported, 1);

        final r2 = await migrateLegacyIfNeeded(
          db,
          readWorkouts: () {
            calls++;
            return [];
          },
          readMetrics: () => [],
        );
        expect(r2, isNull); // flag set: not read again
        expect(calls, 1);

        await db.clearAll();
        final r3 = await migrateLegacyIfNeeded(
          db,
          readWorkouts: () => throw StateError('box not open'),
          readMetrics: () => [],
        );
        expect(r3, isNull);
        expect(db.getFlag(kMigrationFlag), isFalse); // not marked done
      },
    );
  });
}
