import 'dart:convert';
import 'dart:io';

import 'package:flutter_app/data/app_database.dart';
import 'package:flutter_app/data/models/meal.dart';
import 'package:flutter_app/screens/meal_edit_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

Meal meal(
  String id,
  DateTime d, {
  double p = 30,
  double f = 10,
  double c = 50,
}) => Meal(
  id: id,
  date: d,
  slot: MealSlot.lunch,
  name: id,
  protein: p,
  fat: f,
  carbs: c,
  note: '',
  ai: true,
);

void main() {
  test('kcal is derived from macros', () {
    expect(kcalOf(30, 10, 50), 30 * 4 + 10 * 9 + 50 * 4);
    final t = MacroTotals.of([
      meal('a', DateTime(2025, 1, 1), p: 20, f: 5, c: 30),
      meal('b', DateTime(2025, 1, 1), p: 10, f: 5, c: 20),
    ]);
    expect(t.protein, 30);
    expect(t.fat, 10);
    expect(t.carbs, 50);
    expect(t.kcal, 410);
    final s = t.energyShare;
    expect(s.p + s.f + s.c, closeTo(1, 1e-9));
    expect(MacroTotals.of(const []).kcal, 0);
    expect(MacroTotals.of(const []).energyShare.p, 0);
  });

  test('json round trip', () {
    final m = meal('a', DateTime(2025, 3, 4, 12, 30), p: 12.5);
    final r = Meal.fromJson(
      jsonDecode(jsonEncode(m.toJson())) as Map<String, dynamic>,
    );
    expect(r.id, 'a');
    expect(r.date, m.date);
    expect(r.slot, MealSlot.lunch);
    expect(r.protein, 12.5);
    expect(r.ai, isTrue);
  });

  test('formatGrams and parseGrams', () {
    expect(formatGrams(12), '12');
    expect(formatGrams(12.5), '12.5');
    expect(formatGrams(12.04), '12');
    expect(parseGrams('12.5'), 12.5);
    expect(parseGrams('12,5'), 12.5);
    expect(parseGrams('１２'), 12);
    expect(parseGrams(''), 0);
    expect(parseGrams('abc'), 0);
    expect(parseGrams('-3'), 0);
  });

  test('slot by hour', () {
    expect(MealSlot.forHour(7), MealSlot.breakfast);
    expect(MealSlot.forHour(12), MealSlot.lunch);
    expect(MealSlot.forHour(19), MealSlot.dinner);
  });

  test('db: meals CRUD, backup round trip, key never exported', () async {
    final dir = await Directory.systemTemp.createTemp('meal_db');
    Hive.init(dir.path);
    final db = await AppDatabase.open();
    addTearDown(Hive.close);

    await db.saveMeal(meal('b', DateTime(2025, 5, 2, 19)));
    await db.saveMeal(meal('a', DateTime(2025, 5, 2, 8)));
    await db.saveMeal(meal('c', DateTime(2025, 5, 3, 8)));
    expect(db.mealsOn(DateTime(2025, 5, 2)).map((m) => m.id), ['a', 'b']);
    expect(db.allMeals().first.id, 'c');

    expect(db.openAiKey, isNull);
    expect(db.openAiModel, AppDatabase.defaultOpenAiModel);
    await db.saveOpenAi(key: 'sk-secret-123', model: 'gpt-x');
    expect(db.openAiKey, 'sk-secret-123');
    expect(db.openAiModel, 'gpt-x');

    final text = db.exportBackup();
    expect(text, isNot(contains('sk-secret-123')));
    expect(text, contains('"meals"'));

    await db.deleteMeal('c');
    expect(db.allMeals().length, 2);

    final summary = await db.importBackup(text, replace: true);
    expect(summary.meals, 3);
    expect(db.allMeals().length, 3);
    expect(db.openAiKey, 'sk-secret-123'); // import leaves the key alone

    await db.saveOpenAi(key: '', model: '');
    expect(db.openAiKey, isNull);
    expect(db.openAiModel, AppDatabase.defaultOpenAiModel);
  });
}
