import 'dart:io';

import 'package:flutter_app/data/app_database.dart';
import 'package:flutter_app/data/models/meal.dart';
import 'package:flutter_app/data/models/meal_preset.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  late AppDatabase db;

  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('presets');
    Hive.init(dir.path);
    db = await AppDatabase.open();
  });
  tearDown(() async => Hive.close());

  test('defaults until edited, then the saved list wins', () async {
    expect(db.mealPresets(), isNotEmpty);
    await db.saveMealPresets(const [
      MealPreset(id: 'a', name: 'X', protein: 10, fat: 1, carbs: 2),
    ]);
    expect(db.mealPresets().map((p) => p.name), ['X']);
    await db.saveMealPresets(const []);
    expect(db.mealPresets(), isEmpty); // an emptied list stays empty
  });

  test('toMeal: auto slot follows the time, fixed slot wins', () {
    const auto = MealPreset(id: 'a', name: 'A', protein: 1, fat: 1, carbs: 1);
    final now = DateTime(2025, 5, 10, 18, 30);
    final day = DateTime(2025, 5, 10);
    final m = auto.toMeal(mealId: 'm', day: day, now: now, isToday: true);
    expect(m.slot, MealSlot.dinner);
    expect(m.date, DateTime(2025, 5, 10, 18, 30));

    final past = auto.toMeal(
      mealId: 'm',
      day: DateTime(2025, 5, 8),
      now: now,
      isToday: false,
    );
    expect(past.date.day, 8);
    expect(past.date.hour, 19);

    final snack = auto
        .copyWith(slot: MealSlot.snack)
        .toMeal(mealId: 'm', day: day, now: now, isToday: true);
    expect(snack.slot, MealSlot.snack);
    expect(snack.date.hour, 15);
    expect(snack.kcal, closeTo(17, 1e-9));
  });

  test(
    'presets survive export -> replace import; old backups keep them',
    () async {
      await db.saveMealPresets(const [
        MealPreset(
          id: 'a',
          name: '納豆',
          slot: MealSlot.breakfast,
          protein: 8,
          fat: 5,
          carbs: 6,
        ),
      ]);
      final json = db.exportBackup();
      await db.saveMealPresets(const []);
      await db.importBackup(json, replace: true);
      final p = db.mealPresets().single;
      expect(p.name, '納豆');
      expect(p.slot, MealSlot.breakfast);
      expect(p.protein, 8);

      // a backup without the key (made before this feature) leaves them alone
      final old = json.replaceFirst('"mealPresets"', '"x_ignored"');
      await db.importBackup(old);
      expect(db.mealPresets().single.name, '納豆');
    },
  );
}
