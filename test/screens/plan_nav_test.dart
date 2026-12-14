import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_app/data/app_database.dart';
import 'package:flutter_app/data/models/body_weight_entry.dart';
import 'package:flutter_app/data/models/meal.dart';
import 'package:flutter_app/data/models/plan.dart';
import 'package:flutter_app/data/models/taxonomy.dart';
import 'package:flutter_app/data/models/workout_session.dart';
import 'package:flutter_app/screens/main_screen.dart';
import 'package:flutter_app/screens/meals_screen.dart';
import 'package:flutter_app/screens/plan_screen.dart';
import 'package:flutter_app/services/coach.dart';
import 'package:flutter_app/services/meal_analyzer.dart'
    show AiErrorKind, AiException;
import 'package:flutter_app/session/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:provider/provider.dart';

class FakeCoach implements CoachService {
  FakeCoach({this.report, this.error});
  final CoachReport? report;
  final AiException? error;
  Map<String, dynamic>? seen;
  @override
  Future<CoachReport> analyze(
    Map<String, dynamic> context, {
    required bool ja,
  }) async {
    seen = context;
    if (error != null) throw error!;
    return report!;
  }
}

Future<AppDatabase> openDb(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 4000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  addTearDown(() => tester.runAsync(Hive.close));
  late AppDatabase db;
  await tester.runAsync(() async {
    final dir = await Directory.systemTemp.createTemp('plan_nav');
    Hive.init(dir.path);
    db = await AppDatabase.open();
  });
  return db;
}

Widget app(AppDatabase db, Widget home) => MultiProvider(
  providers: [
    ChangeNotifierProvider<AppDatabase>.value(value: db),
    ChangeNotifierProvider<SessionController>(
      create: (_) => SessionController(db),
    ),
  ],
  child: MaterialApp(home: home),
);

DateTime today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

void main() {
  testWidgets('tab order: workout is left of history, no progress tab', (
    tester,
  ) async {
    final db = await openDb(tester);
    await tester.pumpWidget(app(db, const MainScreen()));
    await tester.pump();
    double x(String k) => tester.getCenter(find.byKey(Key(k))).dx;
    expect(x('tab_today'), lessThan(x('tab_workout')));
    expect(x('tab_workout'), lessThan(x('tab_history')));
    expect(x('tab_history'), lessThan(x('tab_meals')));
    expect(x('tab_meals'), lessThan(x('tab_plan')));
    expect(x('tab_plan'), lessThan(x('tab_settings')));
    expect(find.byKey(const Key('tab_progress')), findsNothing);
    expect(find.byKey(const Key('tab_routines')), findsNothing);
  });

  testWidgets('workout tab has the start card on top, above routines', (
    tester,
  ) async {
    final db = await openDb(tester);
    await tester.pumpWidget(app(db, const MainScreen()));
    await tester.pump();
    await tester.tap(find.byKey(const Key('tab_workout')));
    await tester.pumpAndSettle();
    final start = tester.getTopLeft(
      find.byKey(const Key('start_workout_card')),
    );
    final presets = tester.getTopLeft(find.byKey(const Key('open_presets')));
    expect(start.dy, lessThan(presets.dy));
    expect(find.byKey(const Key('new_routine')), findsOneWidget);
    // Home no longer shows a start card while nothing is running.
    await tester.tap(find.byKey(const Key('tab_today')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('start_workout_card')), findsNothing);
  });

  testWidgets('history contains the progress section behind a switch', (
    tester,
  ) async {
    final db = await openDb(tester);
    await tester.pumpWidget(app(db, const MainScreen()));
    await tester.pump();
    await tester.tap(find.byKey(const Key('tab_history')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('history_calendar')), findsOneWidget);
    expect(find.byKey(const Key('progress_empty')), findsNothing);
    await tester.tap(find.text('進捗'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('progress_empty')), findsOneWidget);
    expect(find.byKey(const Key('history_calendar')), findsNothing);
    await tester.tap(find.text('記録'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('history_calendar')), findsOneWidget);
  });

  testWidgets('planned days show on the history calendar', (tester) async {
    final db = await openDb(tester);
    final t = today();
    // a day later this month if possible, else use today itself
    final target = t.day < 27 ? DateTime(t.year, t.month, t.day + 1) : t;
    await tester.runAsync(
      () => db.savePlannedDays([
        PlannedDay(target, const [MuscleGroup.chest]),
        PlannedDay(DateTime(t.year - 1, 1, 5), const [MuscleGroup.back]),
      ]),
    );
    await tester.pumpWidget(app(db, const MainScreen()));
    await tester.pump();
    await tester.tap(find.byKey(const Key('tab_history')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cal_planned_icon')), findsOneWidget);
    expect(find.byKey(Key('cal_plan_${target.day}')), findsOneWidget);
  });

  testWidgets('plan: settings, proposal, add to calendar, clear', (
    tester,
  ) async {
    final db = await openDb(tester);
    await tester.pumpWidget(app(db, const MainScreen()));
    await tester.pump();
    await tester.tap(find.byKey(const Key('tab_plan')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('plan_n_4')));
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    await tester.pumpAndSettle();
    expect(db.trainingPlan!.sessionsPerWeek, 4);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('plan_g_shoulders')));
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    await tester.pumpAndSettle();
    expect(db.trainingPlan!.groups, contains(MuscleGroup.shoulders));
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('plan_block_7')));
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    await tester.pumpAndSettle();
    expect(db.trainingPlan!.blockedWeekdays, [7]);

    await tester.ensureVisible(find.byKey(const Key('plan_generate')));
    await tester.tap(find.byKey(const Key('plan_generate')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('plan_proposal')), findsOneWidget);
    expect(find.byKey(const Key('plan_conflicts')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('plan_accept')));
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('plan_accept')));
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    await tester.pumpAndSettle();
    final planned = db.plannedDays();
    expect(planned, isNotEmpty);
    expect(planned.every((d) => d.date.weekday != 7), isTrue);
    expect(find.byKey(const Key('plan_proposal')), findsNothing);
    expect(find.byKey(const Key('plan_saved_title')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('plan_clear')));
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('plan_clear')));
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    await tester.pumpAndSettle();
    expect(db.plannedDays(), isEmpty);
  });

  testWidgets('goal dialog: auto numbers from body data, save, progress bars', (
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
      await db.saveMeal(
        Meal(
          id: 'm',
          date: DateTime.now(),
          slot: MealSlot.lunch,
          name: 'x',
          protein: 40,
          fat: 20,
          carbs: 100,
        ),
      );
    });
    await tester.pumpWidget(app(db, const PlanScreen()));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('goal_set')));
    await tester.tap(find.byKey(const Key('goal_set')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('goal_mode_cut')));
    await tester.pumpAndSettle();
    final p = tester.widget<TextField>(find.byKey(const Key('goal_p')));
    expect(p.controller!.text, '160'); // 2 g/kg x 80 kg
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('goal_save')));
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    await tester.pumpAndSettle();
    final g = db.nutritionGoal!;
    expect(g.mode, GoalMode.cut);
    expect(g.protein, 160);
    expect(find.byKey(const Key('goal_title')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('goal_bar_p_text'))).data,
      '40 / 160 g',
    );
    for (final s in MealSlot.values) {
      expect(find.byKey(Key('suggest_${s.id}')), findsOneWidget);
    }
  });

  testWidgets('goal dialog without body data explains what is missing', (
    tester,
  ) async {
    final db = await openDb(tester);
    await tester.pumpWidget(app(db, const PlanScreen()));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('goal_set')));
    await tester.tap(find.byKey(const Key('goal_set')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('goal_mode_bulk')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('goal_note')), findsOneWidget);
    // saving an empty goal is refused
    await tester.tap(find.byKey(const Key('goal_save')));
    await tester.pumpAndSettle();
    expect(db.nutritionGoal, isNull);
  });

  CoachReport report({bool withGoal = true}) => CoachReport(
    createdAt: DateTime(2025, 6, 10),
    summary: '全体として順調です。',
    goalVerdict: withGoal ? 'adjust' : 'keep',
    goalAdvice: 'もう少し食べましょう。',
    foodAdvice: const ['納豆を足す'],
    trainingAdvice: const ['脚を増やす'],
    suggestedGoal: withGoal
        ? (kcal: 2600, protein: 150, fat: 70, carbs: 340)
        : null,
  );

  testWidgets('coach needs a key, then shows the AI report and can apply it', (
    tester,
  ) async {
    final db = await openDb(tester);
    final fake = FakeCoach(report: report());
    await tester.pumpWidget(app(db, PlanScreen(coachBuilder: (_) => fake)));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('coach_key')));
    expect(find.byKey(const Key('coach_key')), findsOneWidget);
    expect(find.byKey(const Key('coach_run')), findsNothing);

    await tester.runAsync(() => db.saveOpenAi(key: 'sk-x'));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('coach_run')));
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('coach_run')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(fake.seen, isNotNull);
    expect((fake.seen!['last_14_days'] as List).length, 14);
    expect(find.byKey(const Key('coach_summary')), findsOneWidget);
    expect(find.byKey(const Key('coach_food')), findsOneWidget);
    expect(find.byKey(const Key('coach_training')), findsOneWidget);
    expect(find.byKey(const Key('coach_suggested')), findsOneWidget);
    // the report is kept for the next visit
    expect(db.coachReport, isNotNull);
    expect(jsonDecode(db.coachReport!)['summary'], '全体として順調です。');

    await tester.ensureVisible(find.byKey(const Key('coach_apply')));
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('coach_apply')));
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    await tester.pumpAndSettle();
    expect(db.nutritionGoal!.protein, 150);
    expect(db.nutritionGoal!.carbs, 340);
  });

  testWidgets('coach errors are shown, not swallowed', (tester) async {
    final db = await openDb(tester);
    await tester.runAsync(() => db.saveOpenAi(key: 'sk-x'));
    final fake = FakeCoach(
      error: const AiException(AiErrorKind.quota, 'no credit'),
    );
    await tester.pumpWidget(app(db, PlanScreen(coachBuilder: (_) => fake)));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('coach_run')));
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('coach_run')));
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('coach_error')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('coach_error'))).data,
      contains('429'),
    );
    expect(find.byKey(const Key('coach_summary')), findsNothing);
  });

  testWidgets('energy card ties training kcal to the day\'s records', (
    tester,
  ) async {
    final db = await openDb(tester);
    final now = DateTime.now();
    final d = DateTime(now.year, now.month, now.day);
    await tester.runAsync(() async {
      await db.saveSettings(
        db.settings.copyWith(sex: 'male', age: 30, heightCm: 175),
      );
      await db.saveBodyWeight(
        BodyWeightEntry(
          id: 'w',
          date: d.subtract(const Duration(days: 3)),
          kg: 80,
        ),
      );
      // a finished 45 min workout earlier today
      await db.saveSession(
        WorkoutSession(
          id: 'done',
          startedAt: d.add(const Duration(minutes: 1)),
          endedAt: d.add(const Duration(minutes: 46)),
        ),
      );
    });
    await tester.pumpWidget(app(db, MealsScreen(now: d)));
    await tester.pump();
    final txt = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const Key('energy_training_link')),
        matching: find.byType(Text),
      ),
    );
    expect(txt.data, contains('1回'));
    expect(txt.data, contains('45分'));
    expect(txt.data, isNot(contains('実施中')));
  });

  testWidgets('energy card says so when the day has no workout', (
    tester,
  ) async {
    final db = await openDb(tester);
    final now = DateTime.now();
    final d = DateTime(now.year, now.month, now.day);
    await tester.runAsync(() async {
      await db.saveSettings(
        db.settings.copyWith(sex: 'male', age: 30, heightCm: 175),
      );
      await db.saveBodyWeight(BodyWeightEntry(id: 'w', date: d, kg: 80));
    });
    await tester.pumpWidget(app(db, MealsScreen(now: d)));
    await tester.pump();
    final txt = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const Key('energy_training_link')),
        matching: find.byType(Text),
      ),
    );
    expect(txt.data, contains('なし'));
  });
}
