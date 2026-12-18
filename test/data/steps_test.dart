import 'dart:io';

import 'package:flutter_app/data/app_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  late Directory dir;
  late AppDatabase db;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('steps');
    Hive.init(dir.path);
    db = await AppDatabase.open();
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('set, overwrite and read back by calendar day (time ignored)', () async {
    await db.setSteps(DateTime(2025, 6, 10, 21, 30), 5000);
    expect(db.stepsOn(DateTime(2025, 6, 10, 8)), 5000);
    await db.setSteps(DateTime(2025, 6, 10), 7200);
    expect(db.stepsOn(DateTime(2025, 6, 10)), 7200);
    expect(db.allSteps().length, 1);
    expect(db.stepsOn(DateTime(2025, 6, 11)), isNull);
  });

  test('null or 0 removes the day', () async {
    await db.setSteps(DateTime(2025, 6, 10), 5000);
    await db.setSteps(DateTime(2025, 6, 10), null);
    expect(db.allSteps(), isEmpty);
    await db.setSteps(DateTime(2025, 6, 10), 100);
    await db.setSteps(DateTime(2025, 6, 10), 0);
    expect(db.allSteps(), isEmpty);
  });

  test('backup: steps export, replace-import and merge-import', () async {
    await db.setSteps(DateTime(2025, 6, 10), 5000);
    await db.setSteps(DateTime(2025, 6, 11), 9000);
    final json = db.exportBackup();
    expect(json, contains('"2025-06-10": 5000'));

    await db.setSteps(DateTime(2025, 6, 10), 1);
    await db.setSteps(DateTime(2025, 6, 12), 3000);
    // merge: the imported day wins, other days stay
    final m = await db.importBackup(json, replace: false);
    expect(m.steps, 2);
    expect(db.stepsOn(DateTime(2025, 6, 10)), 5000);
    expect(db.stepsOn(DateTime(2025, 6, 12)), 3000);
    // replace: only the backup's days remain
    await db.importBackup(json, replace: true);
    expect(db.allSteps().keys, {DateTime(2025, 6, 10), DateTime(2025, 6, 11)});
  });

  test(
    'an older backup without steps keeps steps on merge, clears on replace',
    () async {
      await db.setSteps(DateTime(2025, 6, 10), 5000);
      const old =
          '{"format":"strength-log-backup","version":1,"sessions":[],"routines":[],"bodyWeights":[]}';
      await db.importBackup(old, replace: false);
      expect(db.stepsOn(DateTime(2025, 6, 10)), 5000);
      await db.importBackup(old, replace: true);
      expect(db.allSteps(), isEmpty);
    },
  );

  test('corrupt step values are ignored, not fatal', () async {
    await db.setSteps(DateTime(2025, 6, 10), 5000);
    final json = db.exportBackup().replaceAll(
      '"2025-06-10": 5000',
      '"2025-06-10": "abc", "bad-date": 5, "2025-06-11": -3, "2025-06-12": 4000',
    );
    await db.importBackup(json, replace: true);
    expect(db.allSteps(), {DateTime(2025, 6, 12): 4000});
  });

  test('goal: set, clear, and round-trip through the backup', () async {
    expect(db.stepsGoal, isNull);
    await db.setStepsGoal(8000);
    expect(db.stepsGoal, 8000);
    final json = db.exportBackup();
    await db.setStepsGoal(null);
    expect(db.stepsGoal, isNull);
    await db.importBackup(json, replace: false);
    expect(db.stepsGoal, 8000);
    // an older backup without a goal leaves it alone on merge...
    await db.setStepsGoal(5000);
    final noGoal = (db.exportBackup()).replaceAll('"stepsGoal": 5000,', '');
    await db.importBackup(noGoal, replace: false);
    expect(db.stepsGoal, 5000);
    // ...and clears it on replace
    await db.importBackup(noGoal, replace: true);
    expect(db.stepsGoal, isNull);
  });
}
