import 'package:flutter/material.dart';
import 'package:flutter_app/data/models/meal.dart';
import 'package:flutter_app/data/models/plan.dart';
import 'package:flutter_app/l10n/strings.dart';
import 'package:flutter_app/screens/meal_charts.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(MacroTotals total, NutritionGoal? goal) => MaterialApp(
  home: Scaffold(
    body: SingleChildScrollView(
      child: MacroDonutCard(total: total, t: Strings(true), goal: goal),
    ),
  ),
);

String _txt(WidgetTester t, String key) =>
    t.widget<Text>(find.byKey(Key(key))).data!;

void main() {
  testWidgets('no goal: compares with the reference split P15/F25/C60', (
    tester,
  ) async {
    // P 75g (300) + F 55.6g (500) + C 50g (200) = 1000 kcal -> 30/50/20
    await tester.pumpWidget(_wrap(const MacroTotals(75, 500 / 9, 50), null));
    expect(find.byKey(const Key('macro_deviation')), findsOneWidget);
    expect(_txt(tester, 'dev_basis'), contains('P15'));
    expect(_txt(tester, 'dev_p'), '+15 pt');
    expect(_txt(tester, 'dev_f'), '+25 pt');
    expect(_txt(tester, 'dev_c'), '-40 pt');
  });

  testWidgets('with a goal: the goal split is the ideal', (tester) async {
    // goal 100/50/300 -> 400+450+1200 = 2050 kcal -> 19.5 / 22 / 58.5 %
    const goal = NutritionGoal(protein: 100, fat: 50, carbs: 300);
    // eaten exactly in goal proportion -> on target everywhere
    await tester.pumpWidget(_wrap(const MacroTotals(50, 25, 150), goal));
    expect(_txt(tester, 'dev_p'), 'ほぼ理想');
    expect(_txt(tester, 'dev_f'), 'ほぼ理想');
    expect(_txt(tester, 'dev_c'), 'ほぼ理想');
    expect(_txt(tester, 'dev_basis'), contains('目標'));
  });

  testWidgets('nothing logged: no deviation block', (tester) async {
    await tester.pumpWidget(_wrap(const MacroTotals(0, 0, 0), null));
    expect(find.byKey(const Key('macro_deviation')), findsNothing);
  });
}
