import 'dart:convert';

import 'package:flutter_app/data/coach_context.dart';
import 'package:flutter_app/data/models/app_settings.dart';
import 'package:flutter_app/data/models/body_weight_entry.dart';
import 'package:flutter_app/data/models/meal.dart';
import 'package:flutter_app/data/models/plan.dart';
import 'package:flutter_app/data/models/workout_session.dart';
import 'package:flutter_app/data/exercise_library.dart';
import 'package:flutter_app/services/coach.dart';
import 'package:flutter_app/services/meal_analyzer.dart'
    show AiErrorKind, AiException;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response ok(String body) => http.Response.bytes(utf8.encode(body), 200);

String reply(Map<String, Object?> content) => jsonEncode({
  'choices': [
    {
      'message': {'content': jsonEncode(content)},
    },
  ],
});

final good = {
  'summary': 'たんぱく質が不足気味です。',
  'goal_verdict': 'adjust',
  'goal_advice': '体重が減りすぎています。',
  'food_advice': ['納豆を足す', '  ', '鶏むね肉を増やす'],
  'training_advice': ['脚の日を増やす'],
  'has_suggested_goal': true,
  'suggested_kcal': 2600,
  'suggested_protein_g': 150,
  'suggested_fat_g': 70,
  'suggested_carbs_g': 340,
};

OpenAiCoach coach(MockClient c, {String key = 'sk-test'}) => OpenAiCoach(
  apiKey: key,
  model: 'gpt-4.1-mini',
  client: c,
  clock: () => DateTime(2025, 6, 10),
);

Future<AiErrorKind> kindOf(Future<CoachReport> f) async {
  try {
    await f;
  } on AiException catch (e) {
    return e.kind;
  }
  fail('expected AiException');
}

void main() {
  test('success parses the report and sends a strict schema request', () async {
    late http.Request seen;
    final c = coach(
      MockClient((r) async {
        seen = r;
        return ok(reply(good));
      }),
    );
    final r = await c.analyze({'a': 1}, ja: true);
    expect(r.summary, contains('たんぱく質'));
    expect(r.goalVerdict, 'adjust');
    expect(r.foodAdvice, ['納豆を足す', '鶏むね肉を増やす']); // blank dropped
    expect(r.suggestedGoal, (kcal: 2600, protein: 150, fat: 70, carbs: 340));
    final body = jsonDecode(seen.body) as Map;
    expect(body['model'], 'gpt-4.1-mini');
    expect(seen.headers['Authorization'], 'Bearer sk-test');
    expect((body['response_format'] as Map)['json_schema']['strict'], isTrue);
    final msgs = body['messages'] as List;
    expect((msgs.first as Map)['content'], contains('Japanese'));
    expect(jsonDecode((msgs.last as Map)['content'] as String), {'a': 1});
  });

  test('no suggested goal when the model says so', () async {
    final j = {...good, 'has_suggested_goal': false, 'goal_verdict': 'keep'};
    final r = await coach(
      MockClient((_) async => ok(reply(j))),
    ).analyze({}, ja: false);
    expect(r.suggestedGoal, isNull);
    expect(r.goalVerdict, 'keep');
  });

  test('report survives a JSON round trip', () async {
    final r = await coach(
      MockClient((_) async => ok(reply(good))),
    ).analyze({}, ja: true);
    final back = CoachReport.tryParse(jsonEncode(r.toJson()))!;
    expect(back.summary, r.summary);
    expect(back.suggestedGoal, r.suggestedGoal);
    expect(back.trainingAdvice, r.trainingAdvice);
    expect(CoachReport.tryParse('nope'), isNull);
    expect(CoachReport.tryParse(null), isNull);
  });

  test('errors map to kinds', () async {
    Future<CoachReport> with_(int status, [String body = '{}']) => coach(
      MockClient((_) async => http.Response.bytes(utf8.encode(body), status)),
    ).analyze({}, ja: true);
    expect(await kindOf(with_(401)), AiErrorKind.badKey);
    expect(await kindOf(with_(429)), AiErrorKind.quota);
    expect(await kindOf(with_(500)), AiErrorKind.badRequest);
    expect(await kindOf(with_(200, 'garbage')), AiErrorKind.parse);
    expect(
      await kindOf(with_(200, reply({...good, 'summary': ''}))),
      AiErrorKind.parse,
    );
    expect(
      await kindOf(
        coach(
          MockClient((_) async => throw Exception('x')),
        ).analyze({}, ja: true),
      ),
      AiErrorKind.network,
    );
    expect(
      await kindOf(
        coach(
          MockClient((_) async => http.Response('{}', 200)),
          key: ' ',
        ).analyze({}, ja: true),
      ),
      AiErrorKind.noKey,
    );
  });

  test('context holds numbers for days, weeks and months and no free text', () {
    final now = DateTime(2025, 6, 10, 12);
    final defs = {for (final e in kBuiltInExercises) e.id: e};
    final meals = [
      for (var i = 0; i < 20; i++)
        Meal(
          id: 'm$i',
          date: DateTime(2025, 6, 10 - i, 12),
          slot: MealSlot.lunch,
          name: 'SECRET-DISH',
          protein: 40,
          fat: 20,
          carbs: 100,
          note: 'SECRET-NOTE',
        ),
    ];
    final sessions = [
      WorkoutSession(
        id: 's',
        startedAt: DateTime(2025, 6, 9, 18),
        endedAt: DateTime(2025, 6, 9, 19),
        note: 'SECRET-NOTE',
        exercises: [
          SessionExercise(
            exerciseId: 'bench_press',
            note: 'SECRET-NOTE',
            sets: [
              SetEntry(
                weightKg: 60,
                reps: 8,
                completedAt: DateTime(2025, 6, 9, 18, 10),
              ),
            ],
          ),
        ],
      ),
    ];
    final ctx = buildCoachContext(
      now: now,
      settings: const AppSettings(sex: 'male', age: 30, heightCm: 175),
      meals: meals,
      sessions: sessions,
      weights: [BodyWeightEntry(id: 'w', date: DateTime(2025, 5, 1), kg: 80)],
      defs: defs,
      plan: const TrainingPlan(),
      goal: const NutritionGoal(protein: 150, fat: 60, carbs: 300),
    );
    final text = jsonEncode(ctx);
    expect(text.contains('SECRET'), isFalse);
    expect((ctx['last_14_days'] as List).length, 14);
    expect((ctx['last_8_weeks'] as List).length, 8);
    expect((ctx['last_6_months'] as List).length, 6);
    final last = (ctx['last_14_days'] as List).last as Map;
    expect(last['date'], '2025-06-10');
    expect(last['kcal'], 40 * 4 + 20 * 9 + 100 * 4);
    expect(last['est_expenditure_kcal'], isNotNull);
    final yesterday = (ctx['last_14_days'] as List)[12] as Map;
    expect(yesterday['workout_minutes'], 60);
    expect((ctx['nutrition_goal'] as Map)['protein_g'], 150);
    expect(ctx['strength_trends'], isNotEmpty);
  });
}
