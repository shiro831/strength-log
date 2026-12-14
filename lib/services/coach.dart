import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'meal_analyzer.dart' show AiErrorKind, AiException;

/// One piece of advice, optionally with a concrete suggestion.
class CoachReport {
  final DateTime createdAt;
  final String summary;

  /// 'keep' | 'adjust'
  final String goalVerdict;
  final String goalAdvice;
  final List<String> foodAdvice;
  final List<String> trainingAdvice;

  /// Suggested new daily targets when the AI recommends a change.
  final ({int kcal, int protein, int fat, int carbs})? suggestedGoal;
  const CoachReport({
    required this.createdAt,
    required this.summary,
    required this.goalVerdict,
    required this.goalAdvice,
    required this.foodAdvice,
    required this.trainingAdvice,
    this.suggestedGoal,
  });

  Map<String, dynamic> toJson() => {
    'createdAt': createdAt.toIso8601String(),
    'summary': summary,
    'goalVerdict': goalVerdict,
    'goalAdvice': goalAdvice,
    'foodAdvice': foodAdvice,
    'trainingAdvice': trainingAdvice,
    if (suggestedGoal != null)
      'suggestedGoal': {
        'kcal': suggestedGoal!.kcal,
        'protein': suggestedGoal!.protein,
        'fat': suggestedGoal!.fat,
        'carbs': suggestedGoal!.carbs,
      },
  };

  static CoachReport? tryParse(String? raw) {
    if (raw == null) return null;
    try {
      final j = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final g = j['suggestedGoal'];
      return CoachReport(
        createdAt: DateTime.parse(j['createdAt'] as String),
        summary: j['summary'] as String? ?? '',
        goalVerdict: j['goalVerdict'] as String? ?? 'keep',
        goalAdvice: j['goalAdvice'] as String? ?? '',
        foodAdvice: [
          for (final e in (j['foodAdvice'] as List? ?? const [])) '$e',
        ],
        trainingAdvice: [
          for (final e in (j['trainingAdvice'] as List? ?? const [])) '$e',
        ],
        suggestedGoal: g is Map
            ? (
                kcal: (g['kcal'] as num).toInt(),
                protein: (g['protein'] as num).toInt(),
                fat: (g['fat'] as num).toInt(),
                carbs: (g['carbs'] as num).toInt(),
              )
            : null,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Seam for the UI so tests can swap the network out.
abstract class CoachService {
  Future<CoachReport> analyze(Map<String, dynamic> context, {required bool ja});
}

/// Sends the numbers-only summary to OpenAI with the user's own key.
class OpenAiCoach implements CoachService {
  OpenAiCoach({
    required this.apiKey,
    required this.model,
    http.Client? client,
    this.timeout = const Duration(seconds: 90),
    DateTime Function()? clock,
  }) : _client = client ?? http.Client(),
       _clock = clock ?? DateTime.now;

  final String apiKey;
  final String model;
  final Duration timeout;
  final http.Client _client;
  final DateTime Function() _clock;

  static final Uri endpoint = Uri.parse(
    'https://api.openai.com/v1/chat/completions',
  );

  static const _schema = {
    'type': 'object',
    'additionalProperties': false,
    'required': [
      'summary',
      'goal_verdict',
      'goal_advice',
      'food_advice',
      'training_advice',
      'has_suggested_goal',
      'suggested_kcal',
      'suggested_protein_g',
      'suggested_fat_g',
      'suggested_carbs_g',
    ],
    'properties': {
      'summary': {'type': 'string'},
      'goal_verdict': {
        'type': 'string',
        'enum': ['keep', 'adjust'],
      },
      'goal_advice': {'type': 'string'},
      'food_advice': {
        'type': 'array',
        'items': {'type': 'string'},
      },
      'training_advice': {
        'type': 'array',
        'items': {'type': 'string'},
      },
      'has_suggested_goal': {'type': 'boolean'},
      'suggested_kcal': {'type': 'integer'},
      'suggested_protein_g': {'type': 'integer'},
      'suggested_fat_g': {'type': 'integer'},
      'suggested_carbs_g': {'type': 'integer'},
    },
  };

  static String systemPrompt(bool ja) => '''
You are a practical strength-training and nutrition coach for a recreational lifter. You get a JSON summary of the last 14 days, 8 weeks and 6 months: logged meals (kcal, protein, fat, carbs), estimated energy expenditure, workouts per body part, body weight, strength trends (estimated 1RM), the user's nutrition goal and training plan.

Rules:
- Judge actual intake against the goal and against estimated expenditure, and the training done against the plan. Only days with meals logged count as intake; if few days are logged, say that the picture is incomplete instead of guessing.
- Look at trends over the days, weeks and months, not just single days. Compare body-weight change with the energy balance and say whether it fits the goal (cut / maintain / bulk).
- "goal_verdict" is "adjust" only if the numbers clearly support changing the goal or targets; otherwise "keep". Explain why in "goal_advice". If you recommend changing the targets, set has_suggested_goal true and give kcal, protein, fat and carbs (kcal must be consistent with 4/9/4 kcal per gram); otherwise set has_suggested_goal false and all suggested_* to 0.
- "food_advice": 2 to 4 concrete, specific suggestions about what to eat more or less of (everyday Japanese foods are fine), based on the gaps you see (protein shortfall, too little carbohydrate around training, etc.).
- "training_advice": 1 to 3 suggestions about frequency, body-part balance, recovery or progression based on the data.
- "summary": 2 to 3 sentences.
- Be honest and measured. Expenditure is only an estimate. Do not give medical advice; for health concerns tell the user to see a professional. No guilt-tripping.
- Write all text in ${ja ? 'Japanese' : 'English'}.''';

  @override
  Future<CoachReport> analyze(
    Map<String, dynamic> context, {
    required bool ja,
  }) async {
    if (apiKey.trim().isEmpty) {
      throw const AiException(AiErrorKind.noKey, 'API key is not set.');
    }
    final body = jsonEncode({
      'model': model,
      'messages': [
        {'role': 'system', 'content': systemPrompt(ja)},
        {'role': 'user', 'content': jsonEncode(context)},
      ],
      'response_format': {
        'type': 'json_schema',
        'json_schema': {
          'name': 'coach_report',
          'strict': true,
          'schema': _schema,
        },
      },
    });
    final http.Response res;
    try {
      res = await _client
          .post(
            endpoint,
            headers: {
              'Authorization': 'Bearer ${apiKey.trim()}',
              'Content-Type': 'application/json',
            },
            body: body,
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const AiException(AiErrorKind.network, 'The request timed out.');
    } catch (_) {
      throw const AiException(
        AiErrorKind.network,
        'Could not reach OpenAI. Check your connection.',
      );
    }
    final text = utf8.decode(res.bodyBytes);
    if (res.statusCode != 200) throw _errorFor(res.statusCode, text);
    return parseResponse(text, now: _clock());
  }

  static AiException _errorFor(int status, String body) {
    var detail = '';
    try {
      final j = jsonDecode(body) as Map;
      detail = ((j['error'] as Map?)?['message'] as String?) ?? '';
    } catch (_) {}
    if (status == 401) {
      return AiException(
        AiErrorKind.badKey,
        'The API key was rejected (401). $detail'.trim(),
      );
    }
    if (status == 429) {
      return AiException(
        AiErrorKind.quota,
        'Rate limit or no credit left (429). $detail'.trim(),
      );
    }
    return AiException(
      AiErrorKind.badRequest,
      'OpenAI returned an error ($status). $detail'.trim(),
    );
  }

  static CoachReport parseResponse(String body, {required DateTime now}) {
    try {
      final root = jsonDecode(body) as Map;
      final msg = ((root['choices'] as List).first as Map)['message'] as Map;
      final content = msg['content'] as String?;
      if (content == null || content.isEmpty) {
        throw const FormatException('empty content');
      }
      final j = jsonDecode(content) as Map;
      List<String> strs(Object? v) => [
        for (final e in (v as List? ?? const []))
          if ('$e'.trim().isNotEmpty) '$e'.trim(),
      ];
      int n(Object? v, int max) => ((v as num?)?.toInt() ?? 0).clamp(0, max);
      final has = (j['has_suggested_goal'] as bool?) ?? false;
      final kcal = n(j['suggested_kcal'], 8000);
      final protein = n(j['suggested_protein_g'], 600);
      final fat = n(j['suggested_fat_g'], 400);
      final carbs = n(j['suggested_carbs_g'], 1200);
      final verdict = j['goal_verdict'] == 'adjust' ? 'adjust' : 'keep';
      final summary = ((j['summary'] as String?) ?? '').trim();
      if (summary.isEmpty) throw const FormatException('empty summary');
      return CoachReport(
        createdAt: now,
        summary: summary,
        goalVerdict: verdict,
        goalAdvice: ((j['goal_advice'] as String?) ?? '').trim(),
        foodAdvice: strs(j['food_advice']),
        trainingAdvice: strs(j['training_advice']),
        suggestedGoal: has && protein + fat + carbs > 0
            ? (kcal: kcal, protein: protein, fat: fat, carbs: carbs)
            : null,
      );
    } catch (e) {
      throw AiException(
        AiErrorKind.parse,
        'Could not read the AI response ($e).',
      );
    }
  }
}
