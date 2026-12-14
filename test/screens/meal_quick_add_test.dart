import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_app/data/app_database.dart';
import 'package:flutter_app/data/models/meal_preset.dart';
import 'package:flutter_app/screens/meals_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('one tap logs a preset; undo removes it; sheet adds a preset', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    late AppDatabase db;
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('quick_meal');
      Hive.init(dir.path);
      db = await AppDatabase.open();
    });
    final now = DateTime(2025, 5, 10, 12, 10);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppDatabase>.value(
        value: db,
        child: MaterialApp(home: MealsScreen(now: now)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quick_meals')), findsOneWidget);
    expect(find.byKey(const Key('meals_empty')), findsOneWidget);

    Future<void> settleWrite() async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }

    await tester.tap(find.byKey(const Key('quick_preset_egg')));
    await settleWrite();
    expect(find.byKey(const Key('meals_empty')), findsNothing);
    expect(db.mealsOn(DateTime(2025, 5, 10)).single.name, '卵 1個');
    expect(db.mealsOn(DateTime(2025, 5, 10)).single.slot.id, 'lunch');

    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byKey(const Key('quick_undo')));
    await settleWrite();
    expect(db.mealsOn(DateTime(2025, 5, 10)), isEmpty);

    // manage sheet: delete one preset
    final before = db.mealPresets().length;
    await tester.tap(find.byKey(const Key('quick_manage')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('preset_del_preset_egg')));
    await settleWrite();
    await tester.pumpAndSettle();
    expect(db.mealPresets().length, before - 1);
    expect(find.byKey(const Key('preset_preset_egg')), findsNothing);

    // add a new preset through the dialog
    await tester.tap(find.byKey(const Key('preset_add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('preset_name')), '納豆');
    await tester.enterText(find.byKey(const Key('preset_p')), '8');
    await tester.enterText(find.byKey(const Key('preset_f')), '5');
    await tester.enterText(find.byKey(const Key('preset_c')), '6');
    await tester.pump();
    expect(
      tester.widget<Text>(find.byKey(const Key('preset_kcal'))).data,
      '101 kcal',
    );
    await tester.tap(find.byKey(const Key('preset_slot_breakfast')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('preset_save')));
    await tester.pumpAndSettle();
    await settleWrite();
    final added = db.mealPresets().last;
    expect(added.name, '納豆');
    expect(added.slot?.id, 'breakfast');
    expect(added.protein, 8);
    await tester.pump(const Duration(seconds: 6));
    expect(defaultMealPresets(true).length, before);
  });
}
