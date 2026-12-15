import 'package:flutter_app/data/meal_advice.dart';
import 'package:flutter_app/data/models/meal.dart';
import 'package:flutter_app/data/models/plan.dart';
import 'package:flutter_test/flutter_test.dart';

const goal = NutritionGoal(protein: 150, fat: 60, carbs: 300);

List<MealAdvice> adv(
  MacroTotals t, {
  NutritionGoal? g = goal,
  double? kg,
  bool today = true,
  int hour = 20,
}) => mealAdvice(
  total: t,
  goal: g,
  bodyKg: kg,
  isToday: today,
  hour: hour,
  ja: true,
);

void main() {
  test('nothing logged -> no advice', () {
    expect(adv(const MacroTotals(0, 0, 0)), isEmpty);
  });

  test('protein short in the evening: says how much and what to eat', () {
    final r = adv(const MacroTotals(90, 55, 300));
    final p = r.firstWhere((a) => a.kind == AdviceKind.protein);
    expect(p.warn, isTrue);
    expect(p.text, contains('あと60g'));
    expect(p.text, contains('足りません'));
    expect(p.text, contains('鶏むね'));
  });

  test('protein short in the morning: phrased as still to eat', () {
    final r = adv(const MacroTotals(20, 10, 60), hour: 9);
    final p = r.firstWhere((a) => a.kind == AdviceKind.protein);
    expect(p.text, contains('まだ130g'));
    // calories / carbs shortfalls are not nagged about before the day is over
    expect(r.any((a) => a.kind == AdviceKind.kcal), isFalse);
    expect(r.any((a) => a.kind == AdviceKind.carbs), isFalse);
  });

  test('on target -> a green "good" note', () {
    final r = adv(const MacroTotals(150, 60, 300));
    expect(r.single.kind, AdviceKind.good);
    expect(r.single.warn, isFalse);
  });

  test('fat and calorie overshoot are flagged', () {
    final r = adv(const MacroTotals(150, 110, 380));
    expect(r.map((a) => a.kind), containsAll([AdviceKind.fat]));
    expect(r.any((a) => a.kind == AdviceKind.kcal), isTrue);
    expect(r.length, lessThanOrEqualTo(3));
  });

  test('body weight x1.6 overrides the goal protein when weight is known', () {
    // goal says 150 g, but 75 kg x 1.6 = 120 g -> 120 - 40 = 80 g short
    final r = adv(const MacroTotals(40, 20, 80), kg: 75);
    final p = r.firstWhere((a) => a.kind == AdviceKind.protein);
    expect(p.text, contains('あと80g'));
    // 125 g eaten: fine against 120 g even though the goal (150 g) is not met
    final ok = adv(const MacroTotals(125, 60, 300), kg: 75);
    expect(ok.any((a) => a.kind == AdviceKind.protein), isFalse);
  });

  test('without a goal: protein target comes from body weight (1.6 g/kg)', () {
    final r = adv(const MacroTotals(40, 20, 80), g: null, kg: 75);
    final p = r.firstWhere((a) => a.kind == AdviceKind.protein);
    expect(p.text, contains('あと80g')); // 120 - 40
  });

  test('no goal and no weight -> hint to set one', () {
    final r = adv(const MacroTotals(40, 20, 80), g: null);
    expect(r.single.kind, AdviceKind.setGoal);
  });

  test('past day is a review, not an instruction', () {
    final r = adv(const MacroTotals(90, 55, 300), today: false, hour: 9);
    final p = r.firstWhere((a) => a.kind == AdviceKind.protein);
    expect(p.text, contains('不足でした'));
    expect(p.text, isNot(contains('補いましょう')));
  });
}
