import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_app/data/app_database.dart';
import 'package:flutter_app/data/models/meal.dart';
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
  @override
  Future<MealEstimate> analyze(
    Uint8List jpeg, {
    String? hint,
    required bool ja,
  }) async {
    lastHint = hint;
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
      app(
        db,
        MealEditScreen(
          day: day,
          startWithPhoto: true,
          pickImage: () async => _png,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('meal_photo')), findsOneWidget);
    expect(find.byKey(const Key('meal_set_key')), findsOneWidget);
    expect(find.byKey(const Key('meal_analyze')), findsNothing);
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
          startWithPhoto: true,
          pickImage: () async => _png,
          analyzerBuilder: (_) => fake,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.enterText(find.byKey(const Key('meal_hint')), '大盛り');
    await tester.tap(find.byKey(const Key('meal_analyze')));
    await tester.pump();
    await tester.pump();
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
            startWithPhoto: true,
            pickImage: () async => _png,
            analyzerBuilder: (_) => svc,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byKey(const Key('meal_analyze')));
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
    expect(find.text('60g'), findsOneWidget); // protein total
    expect(find.text('15g'), findsOneWidget); // fat total
    expect(find.text('90g'), findsOneWidget); // carbs total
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
    expect(find.textContaining('410'), findsWidgets);
  });
}
