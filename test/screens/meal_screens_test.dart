import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_app/screens/companion_card.dart';
import 'package:flutter_app/data/app_database.dart';
import 'package:flutter_app/data/models/body_weight_entry.dart';
import 'package:flutter_app/data/models/meal.dart';
import 'package:flutter_app/screens/main_screen.dart';
import 'package:flutter_app/session/session_controller.dart';
import 'package:flutter_app/l10n/strings.dart';
import 'package:flutter_app/screens/meal_edit_screen.dart';
import 'package:flutter_app/screens/meals_screen.dart';
import 'package:flutter_app/services/meal_analyzer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:provider/provider.dart';

// 1x1 transparent PNG so Image.memory can decode it.
final Uint8List _png = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

class FakeAnalyzer implements MealAnalysisService {
  FakeAnalyzer({this.result, this.error});
  final MealEstimate? result;
  final AiException? error;
  String? lastHint;
  int calls = 0;
  String? lastText;
  @override
  Future<MealEstimate> analyze(
    Uint8List jpeg, {
    String? hint,
    required bool ja,
  }) async {
    calls++;
    lastHint = hint;
    if (error != null) throw error!;
    return result!;
  }

  @override
  Future<MealEstimate> analyzeText(String meal, {required bool ja}) async {
    calls++;
    lastText = meal;
    if (error != null) throw error!;
    return result!;
  }
}

final _estimate = MealEstimate(
  isFood: true,
  name: '鮭定食',
  confidence: Confidence.medium,
  note: 'ご飯の量が不確か',
  items: const [
    MealItem(name: 'ご飯', grams: 150, protein: 4, fat: 1, carbs: 56),
    MealItem(name: '焼き鮭', grams: 80, protein: 18, fat: 6, carbs: 0),
  ],
);

Future<AppDatabase> openDb(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 4000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  addTearDown(() => tester.runAsync(Hive.close));
  late AppDatabase db;
  await tester.runAsync(() async {
    final dir = await Directory.systemTemp.createTemp('meal_screens');
    Hive.init(dir.path);
    db = await AppDatabase.open();
  });
  return db;
}

Widget app(AppDatabase db, Widget home) => ChangeNotifierProvider.value(
  value: db,
  child: MaterialApp(home: home),
);

final day = DateTime(2025, 6, 10);

Meal seeded(String id, int hour, double p, double f, double c) => Meal(
  id: id,
  date: DateTime(2025, 6, 10, hour),
  slot: MealSlot.forHour(hour),
  name: 'meal $id',
  protein: p,
  fat: f,
  carbs: c,
  note: '',
  ai: false,
);

void main() {
  energyAndTabTests();
  testWidgets('manual entry saves a meal', (tester) async {
    final db = await openDb(tester);
    await tester.pumpWidget(app(db, MealEditScreen(day: day)));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('meal_name')), 'プロテイン');
    await tester.enterText(find.byKey(const Key('meal_p')), '24');
    await tester.enterText(find.byKey(const Key('meal_f')), '1.5');
    await tester.enterText(find.byKey(const Key('meal_c')), '3');
    await tester.pump();
    expect(find.byKey(const Key('meal_kcal')), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('meal_save')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    final saved = db.mealsOn(day);
    expect(saved.length, 1);
    expect(saved.first.name, 'プロテイン');
    expect(saved.first.protein, 24);
    expect(saved.first.fat, 1.5);
    expect(saved.first.ai, isFalse);
  });

  testWidgets('photo without key asks for the key and hides analyze', (
    tester,
  ) async {
    final db = await openDb(tester);
    await tester.pumpWidget(
      app(db, MealEditScreen(day: day, initialPhoto: _png)),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('meal_photo')), findsOneWidget);
    expect(find.byKey(const Key('meal_set_key')), findsOneWidget);
    expect(find.byKey(const Key('meal_analyze')), findsNothing);
  });

  testWidgets('AI estimate button fills P/F/C from the meal name', (
    tester,
  ) async {
    final db = await openDb(tester);
    await tester.runAsync(() => db.saveOpenAi(key: 'sk-x'));
    final fake = FakeAnalyzer(result: _estimate);
    await tester.pumpWidget(
      app(db, MealEditScreen(day: day, analyzerBuilder: (_) => fake)),
    );
    await tester.pump();
    // empty name: asks for a name, nothing is sent
    await tester.tap(find.byKey(const Key('meal_name_ai')));
    await tester.pump();
    expect(fake.calls, 0);
    expect(find.byKey(const Key('meal_error')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('meal_name')), '鮭定食');
    await tester.tap(find.byKey(const Key('meal_name_ai')));
    await tester.pump();
    await tester.pump();
    expect(fake.lastText, '鮭定食');
    expect(find.byKey(const Key('meal_error')), findsNothing);
    expect(find.byKey(const Key('meal_breakdown')), findsOneWidget);
    String field(String k) =>
        tester.widget<TextField>(find.byKey(Key(k))).controller!.text;
    expect(field('meal_p'), '22');
    expect(field('meal_c'), '56');
    // the typed name is kept as it is
    expect(field('meal_name'), '鮭定食');
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('meal_save')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(db.mealsOn(day).single.ai, isTrue);
  });

  testWidgets('AI estimate by name shows API errors', (tester) async {
    final db = await openDb(tester);
    await tester.runAsync(() => db.saveOpenAi(key: 'sk-x'));
    await tester.pumpWidget(
      app(
        db,
        MealEditScreen(
          day: day,
          analyzerBuilder: (_) =>
              FakeAnalyzer(error: const AiException(AiErrorKind.quota, 'x')),
        ),
      ),
    );
    await tester.pump();
    await tester.enterText(find.byKey(const Key('meal_name')), 'ラーメン');
    await tester.tap(find.byKey(const Key('meal_name_ai')));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('429'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('meal_p')))
          .controller!
          .text,
      '',
    );
  });

  testWidgets('photo button: picks first, then opens the editor', (
    tester,
  ) async {
    final db = await openDb(tester);
    var picked = 0;
    await tester.pumpWidget(
      app(
        db,
        MealsScreen(
          now: day,
          pickImage: () async {
            picked++;
            return _png;
          },
        ),
      ),
    );
    await tester.pump();
    // icon-only button: no text label
    expect(
      find.descendant(
        of: find.byKey(const Key('meal_add_photo')),
        matching: find.byType(Text),
      ),
      findsNothing,
    );
    await tester.tap(find.byKey(const Key('meal_add_photo')));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(picked, 1);
    expect(find.byType(MealEditScreen), findsOneWidget);
    expect(find.byKey(const Key('meal_photo')), findsOneWidget);
  });

  testWidgets('photo button: cancelling the picker opens nothing', (
    tester,
  ) async {
    final db = await openDb(tester);
    await tester.pumpWidget(
      app(db, MealsScreen(now: day, pickImage: () async => null)),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('meal_add_photo')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(MealEditScreen), findsNothing);
  });

  testWidgets('analysis fills the fields and marks the meal as AI', (
    tester,
  ) async {
    final db = await openDb(tester);
    await tester.runAsync(() => db.saveOpenAi(key: 'sk-x'));
    final fake = FakeAnalyzer(result: _estimate);
    await tester.pumpWidget(
      app(
        db,
        MealEditScreen(
          day: day,
          initialPhoto: _png,
          analyzerBuilder: (_) => fake,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();
    // analysed on its own, without tapping the analyze button
    expect(fake.calls, 1);
    await tester.enterText(find.byKey(const Key('meal_hint')), '大盛り');
    await tester.tap(find.byKey(const Key('meal_analyze')));
    await tester.pump();
    await tester.pump();
    expect(fake.calls, 2);
    expect(fake.lastHint, '大盛り');
    expect(find.byKey(const Key('meal_breakdown')), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('meal_p')))
          .controller!
          .text,
      '22',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('meal_c')))
          .controller!
          .text,
      '56',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('meal_name')))
          .controller!
          .text,
      '鮭定食',
    );
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('meal_save')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    final m = db.mealsOn(day).single;
    expect(m.ai, isTrue);
    expect(m.protein, 22);
    expect(m.fat, 7);
  });

  testWidgets('errors and non-food are shown, fields stay untouched', (
    tester,
  ) async {
    final db = await openDb(tester);
    await tester.runAsync(() => db.saveOpenAi(key: 'sk-x'));
    Future<void> tryWith(MealAnalysisService svc) async {
      await tester.pumpWidget(
        app(
          db,
          MealEditScreen(
            key: UniqueKey(),
            day: day,
            initialPhoto: _png,
            analyzerBuilder: (_) => svc,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump();
      await tester.pump();
    }

    await tryWith(
      FakeAnalyzer(error: const AiException(AiErrorKind.badKey, 'x')),
    );
    expect(find.byKey(const Key('meal_error')), findsOneWidget);
    expect(find.textContaining('401'), findsOneWidget);

    await tryWith(
      FakeAnalyzer(error: const AiException(AiErrorKind.quota, 'x')),
    );
    expect(find.textContaining('429'), findsOneWidget);

    await tryWith(
      FakeAnalyzer(
        result: const MealEstimate(
          isFood: false,
          name: '',
          items: [],
          confidence: Confidence.low,
          note: '犬の写真',
        ),
      ),
    );
    expect(find.textContaining('犬の写真'), findsOneWidget);
    expect(find.byKey(const Key('meal_breakdown')), findsNothing);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('meal_p')))
          .controller!
          .text,
      '',
    );
  });

  testWidgets('meals screen totals, day navigation and empty state', (
    tester,
  ) async {
    final db = await openDb(tester);
    await tester.runAsync(() async {
      await db.saveMeal(seeded('a', 8, 20, 5, 30));
      await db.saveMeal(seeded('b', 19, 40, 10, 60));
    });
    await tester.pumpWidget(app(db, MealsScreen(now: day)));
    await tester.pump();
    expect(find.byKey(const Key('meals_empty')), findsNothing);
    // the P / F / C grams are shown once, in the donut card (not under kcal)
    expect(find.byKey(const Key('total_p')), findsNothing);
    expect(find.byKey(const Key('total_f')), findsNothing);
    expect(find.byKey(const Key('total_c')), findsNothing);
    expect(tester.widget<Text>(find.byKey(const Key('donut_g_p'))).data, '60g');
    expect(tester.widget<Text>(find.byKey(const Key('donut_g_f'))).data, '15g');
    expect(tester.widget<Text>(find.byKey(const Key('donut_g_c'))).data, '90g');
    expect(find.byKey(const Key('total_kcal')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('total_kcal'))).data,
      contains('735'),
    );
    expect(find.byKey(const Key('meal_a')), findsOneWidget);

    // next is disabled on "today"
    expect(
      tester.widget<IconButton>(find.byKey(const Key('meal_next'))).onPressed,
      isNull,
    );
    await tester.tap(find.byKey(const Key('meal_prev')));
    await tester.pump();
    expect(find.byKey(const Key('meals_empty')), findsOneWidget);
    expect(find.byKey(const Key('meal_a')), findsNothing);
  });

  testWidgets('home card shows today macros', (tester) async {
    final db = await openDb(tester);
    final now = DateTime.now();
    await tester.runAsync(
      () => db.saveMeal(
        Meal(
          id: 'z',
          date: now,
          slot: MealSlot.lunch,
          name: 'x',
          protein: 30,
          fat: 10,
          carbs: 50,
          note: '',
          ai: false,
        ),
      ),
    );
    await tester.pumpWidget(
      app(
        db,
        Scaffold(
          body: MealsHomeCard(db: db, t: Strings(db.settings.isJa)),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('home_macros')), findsOneWidget);
    expect(
      find.byKey(const Key('home_chart')),
      findsNothing,
    ); // removed from home
    expect(find.textContaining('410'), findsWidgets);
    // camera icon (no text) on the home card
    expect(find.byKey(const Key('home_meal_photo')), findsOneWidget);
  });
}

void energyAndTabTests() {
  testWidgets('without body data the energy card asks for it', (tester) async {
    final db = await openDb(tester);
    await tester.pumpWidget(app(db, MealsScreen(now: day)));
    await tester.pump();
    expect(find.byKey(const Key('energy_setup')), findsOneWidget);
    expect(find.byKey(const Key('energy_total')), findsNothing);
    expect(find.byKey(const Key('macro_donut')), findsOneWidget);
    expect(find.byKey(const Key('trend_chart')), findsOneWidget);
    expect(find.byKey(const Key('trend_empty')), findsOneWidget);
  });

  testWidgets('with body data it compares intake with expenditure', (
    tester,
  ) async {
    final db = await openDb(tester);
    await tester.runAsync(() async {
      await db.saveSettings(
        db.settings.copyWith(sex: 'male', age: 30, heightCm: 175),
      );
      await db.saveBodyWeight(
        BodyWeightEntry(id: 'w', date: DateTime(2025, 6, 1), kg: 80),
      );
      await db.saveMeal(seeded('a', 12, 40, 20, 100)); // 740 kcal
    });
    await tester.pumpWidget(app(db, MealsScreen(now: day)));
    await tester.pump();
    expect(find.byKey(const Key('energy_setup')), findsNothing);
    // basal 1748.75 * 1.2 = 2098.5 -> 2,099
    expect(
      tester.widget<Text>(find.byKey(const Key('energy_total'))).data,
      '2,099 kcal',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('energy_intake'))).data,
      '740 kcal',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('energy_pct'))).data,
      '35%',
    );
    expect(find.byKey(const Key('energy_headline')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('donut_g_p'))).data, '40g');
    expect(
      tester.widget<Text>(find.byKey(const Key('donut_pct_c'))).data,
      '54%',
    ); // 400 / 740
    expect(find.byKey(const Key('trend_avg')), findsOneWidget);
    expect(find.byKey(const Key('trend_pfc_avg')), findsOneWidget);
    // there is one combined chart (no separate PFC card) and the ranges switch
    expect(find.byKey(const Key('trend_pfc')), findsNothing);
    await tester.tap(find.byKey(const Key('trend_30')));
    await tester.pump();
    expect(find.byKey(const Key('trend_chart')), findsOneWidget);
    await tester.tap(find.byKey(const Key('trend_1y')));
    await tester.pump();
    expect(find.byKey(const Key('trend_note')), findsOneWidget);
    expect(find.byKey(const Key('trend_avg')), findsOneWidget);
    await tester.tap(find.byKey(const Key('trend_10y')));
    await tester.pump();
    expect(find.byKey(const Key('trend_note')), findsOneWidget);
    expect(find.byKey(const Key('trend_avg')), findsOneWidget);
  });

  testWidgets('body data dialog validates and saves profile + weight', (
    tester,
  ) async {
    final db = await openDb(tester);
    await tester.pumpWidget(app(db, MealsScreen(now: day)));
    await tester.pump();
    await tester.tap(find.byKey(const Key('energy_setup')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('energy_save')));
    await tester.pump();
    expect(find.byKey(const Key('energy_error')), findsOneWidget);

    await tester.tap(find.byKey(const Key('energy_sex_male')));
    await tester.enterText(find.byKey(const Key('energy_age')), '30');
    await tester.enterText(find.byKey(const Key('energy_height')), '175');
    await tester.enterText(find.byKey(const Key('energy_weight')), '80');
    await tester.tap(find.byKey(const Key('energy_act_light')));
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('energy_save')));
      await Future<void>.delayed(const Duration(milliseconds: 80));
    });
    await tester.pumpAndSettle();
    final s = db.settings;
    expect(s.sex, 'male');
    expect(s.age, 30);
    expect(s.heightCm, 175);
    expect(s.activity, 'light');
    expect(db.allBodyWeights().single.kg, 80);
    expect(find.byKey(const Key('energy_total')), findsOneWidget);
  });

  testWidgets('meals is a bottom tab and the home card switches to it', (
    tester,
  ) async {
    final db = await openDb(tester);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppDatabase>.value(value: db),
          ChangeNotifierProvider<SessionController>(
            create: (_) => SessionController(db),
          ),
        ],
        child: const MaterialApp(home: MainScreen()),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('tab_meals')), findsOneWidget);
    await tester.tap(find.byKey(const Key('meals_home_card')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('macro_donut')), findsOneWidget);
    // tab bar is still there: it switched tabs rather than pushing a page
    expect(find.byKey(const Key('tab_meals')), findsOneWidget);
    await tester.tap(find.byKey(const Key('tab_today')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab_meals')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('macro_summary')), findsOneWidget);
  });

  testWidgets('home shows the meals card above the companion', (tester) async {
    final db = await openDb(tester);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppDatabase>.value(value: db),
          ChangeNotifierProvider<SessionController>(
            create: (_) => SessionController(db),
          ),
        ],
        child: const MaterialApp(home: MainScreen()),
      ),
    );
    await tester.pump();
    final meals = tester.getTopLeft(find.byKey(const Key('meals_home_card')));
    final pet = tester.getTopLeft(find.byType(CompanionCard));
    expect(meals.dy, lessThan(pet.dy));
  });
}
