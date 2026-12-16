import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// One dish / ingredient the model recognised in the photo.
class MealItem {
  final String name;
  final double grams;
  final double protein;
  final double fat;
  final double carbs;
  const MealItem({
    required this.name,
    required this.grams,
    required this.protein,
    required this.fat,
    required this.carbs,
  });
}

enum Confidence { low, medium, high }

/// What the model thinks is on the plate. Totals are always the sum of
/// [items], so they can never disagree with the breakdown.
class MealEstimate {
  final bool isFood;
  final String name;
  final List<MealItem> items;
  final Confidence confidence;
  final String note;
  const MealEstimate({
    required this.isFood,
    required this.name,
    required this.items,
    required this.confidence,
    required this.note,
  });

  double get protein => _round1(items.fold(0.0, (s, i) => s + i.protein));
  double get fat => _round1(items.fold(0.0, (s, i) => s + i.fat));
  double get carbs => _round1(items.fold(0.0, (s, i) => s + i.carbs));
}

double _round1(double v) => (v * 10).round() / 10;

enum AiErrorKind { noKey, badKey, quota, network, badRequest, parse, notFood }

class AiException implements Exception {
  final AiErrorKind kind;
  final String message;
  const AiException(this.kind, this.message);
  @override
  String toString() => message;
}

/// Seam for the UI so tests can swap the network out.
abstract class MealAnalysisService {
  Future<MealEstimate> analyze(
    Uint8List jpeg, {
    String? hint,
    required bool ja,
  });

  /// Estimates from the meal's name alone (e.g. "鶏むね肉200gとご飯").
  Future<MealEstimate> analyzeText(String meal, {required bool ja});
}

/// Calls the OpenAI Chat Completions API straight from the app with the
/// user's own key (this is a personal, serverless app).
class OpenAiMealAnalyzer implements MealAnalysisService {
  OpenAiMealAnalyzer({
    required this.apiKey,
    required this.model,
    http.Client? client,
    this.timeout = const Duration(seconds: 60),
  }) : _client = client ?? http.Client();

  final String apiKey;
  final String model;
  final Duration timeout;
  final http.Client _client;

  static final Uri endpoint = Uri.parse(
    'https://api.openai.com/v1/chat/completions',
  );

  static const _schema = {
    'type': 'object',
    'additionalProperties': false,
    'required': ['is_food', 'name', 'items', 'confidence', 'note'],
    'properties': {
      'is_food': {'type': 'boolean'},
      'name': {'type': 'string'},
      'confidence': {
        'type': 'string',
        'enum': ['low', 'medium', 'high'],
      },
      'note': {'type': 'string'},
      'items': {
        'type': 'array',
        'items': {
          'type': 'object',
          'additionalProperties': false,
          'required': ['name', 'grams', 'protein_g', 'fat_g', 'carbs_g'],
          'properties': {
            'name': {'type': 'string'},
            'grams': {'type': 'number'},
            'protein_g': {'type': 'number'},
            'fat_g': {'type': 'number'},
            'carbs_g': {'type': 'number'},
          },
        },
      },
    },
  };

  static String systemPrompt(bool ja) =>
      '''
You estimate the macronutrients of a meal from a photo for someone who lifts weights and logs protein, fat and carbohydrate.

Rules:
- List every distinct dish or ingredient you can see as an item, with the estimated served weight in grams (cooked / as eaten) and its protein, fat and carbohydrate in grams.
- Judge portion size from the plate, bowl, cutlery and other objects for scale. Typical Japanese restaurant and home portions are common.
- Include visible cooking oil, sauces and dressings in the fat and carbohydrate numbers.
- Be realistic. Do not inflate or deflate. If unsure, pick the most likely value and lower the confidence.
- "name" is a short name for the whole meal. "note" is one short sentence about the biggest uncertainty (for example hidden ingredients or portion size).
- If the photo does not show food or drink, set is_food to false, return no items, and explain in "note".
- If the user adds a hint, trust it over your own guess.
- Write "name", the item names and "note" in ${ja ? 'Japanese' : 'English'}.
- Do not output calories; they are computed from the macros.''';

  static String textSystemPrompt(bool ja) =>
      '''
You estimate the macronutrients of a meal from its name or short description for someone who lifts weights and logs protein, fat and carbohydrate.

Rules:
- Split the meal into its distinct dishes / ingredients as items, with the estimated served weight in grams (cooked / as eaten) and protein, fat and carbohydrate in grams for each.
- If the text gives amounts (for example "200g", "2 eggs", "large rice"), use them exactly. Otherwise assume one typical Japanese serving (a standard restaurant or home portion) and say so in "note".
- Include normal cooking oil, sauces and dressings for that dish in the fat and carbohydrate numbers.
- Be realistic. Do not inflate or deflate. If unsure, pick the most likely value and lower the confidence.
- "name" is a short name for the whole meal. "note" is one short sentence about the biggest assumption (for example the portion size).
- If the text is not food or drink, set is_food to false, return no items, and explain in "note".
- Write "name", the item names and "note" in ${ja ? 'Japanese' : 'English'}.
- Do not output calories; they are computed from the macros.''';

  @override
  Future<MealEstimate> analyzeText(String meal, {required bool ja}) async {
    final text = meal.trim();
    if (text.isEmpty) {
      throw const AiException(AiErrorKind.notFood, 'The meal name is empty.');
    }
    return _call(textSystemPrompt(ja), [
      {
        'type': 'text',
        'text':
            'Estimate the protein, fat and carbohydrate of this meal: $text',
      },
    ]);
  }

  @override
  Future<MealEstimate> analyze(
    Uint8List jpeg, {
    String? hint,
    required bool ja,
  }) async {
    final dataUrl = 'data:image/jpeg;base64,${base64Encode(jpeg)}';
    final userText = (hint == null || hint.trim().isEmpty)
        ? 'Estimate the protein, fat and carbohydrate of this meal.'
        : 'Estimate the protein, fat and carbohydrate of this meal. '
              'Hint from the user: ${hint.trim()}';
    return _call(systemPrompt(ja), [
      {'type': 'text', 'text': userText},
      {
        'type': 'image_url',
        'image_url': {'url': dataUrl, 'detail': 'auto'},
      },
    ]);
  }

  Future<MealEstimate> _call(
    String system,
    List<Map<String, Object>> user,
  ) async {
    if (apiKey.trim().isEmpty) {
      throw const AiException(AiErrorKind.noKey, 'API key is not set.');
    }
    final body = jsonEncode({
      'model': model,
      'messages': [
        {'role': 'system', 'content': system},
        {'role': 'user', 'content': user},
      ],
      'response_format': {
        'type': 'json_schema',
        'json_schema': {
          'name': 'meal_estimate',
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
    return parseResponse(text);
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

  /// Parses a Chat Completions response body into an estimate.
  static MealEstimate parseResponse(String body) {
    try {
      final root = jsonDecode(body) as Map;
      final msg = ((root['choices'] as List).first as Map)['message'] as Map;
      final content = msg['content'] as String?;
      if (content == null || content.isEmpty) {
        throw const FormatException('empty content');
      }
      final j = jsonDecode(content) as Map;
      double num0(Object? v, double max) =>
          ((v as num?)?.toDouble() ?? 0).clamp(0, max).toDouble();
      final items = [
        for (final e in (j['items'] as List? ?? const []))
          MealItem(
            name: ((e as Map)['name'] as String?) ?? '',
            grams: num0(e['grams'], 5000),
            protein: num0(e['protein_g'], 500),
            fat: num0(e['fat_g'], 500),
            carbs: num0(e['carbs_g'], 1000),
          ),
      ];
      final conf = Confidence.values.firstWhere(
        (c) => c.name == j['confidence'],
        orElse: () => Confidence.medium,
      );
      return MealEstimate(
        isFood: (j['is_food'] as bool?) ?? items.isNotEmpty,
        name: ((j['name'] as String?) ?? '').trim(),
        items: items,
        confidence: conf,
        note: ((j['note'] as String?) ?? '').trim(),
      );
    } catch (e) {
      throw AiException(
        AiErrorKind.parse,
        'Could not read the AI response ($e).',
      );
    }
  }
}
