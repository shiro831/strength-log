import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_app/services/meal_analyzer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String reply(Map<String, Object?> content) => jsonEncode({
  'choices': [
    {
      'message': {'content': jsonEncode(content)},
    },
  ],
});

final good = {
  'is_food': true,
  'name': '鮭定食',
  'confidence': 'high',
  'note': 'ご飯の量が不確か',
  'items': [
    {
      'name': 'ご飯',
      'grams': 150,
      'protein_g': 3.8,
      'fat_g': 0.5,
      'carbs_g': 55.7,
    },
    {
      'name': '焼き鮭',
      'grams': 80,
      'protein_g': 17.9,
      'fat_g': 6.2,
      'carbs_g': 0.1,
    },
  ],
};

OpenAiMealAnalyzer analyzer(MockClient c, {String key = 'sk-test'}) =>
    OpenAiMealAnalyzer(apiKey: key, model: 'gpt-4.1-mini', client: c);

Future<MealEstimate> run(OpenAiMealAnalyzer a, {String? hint}) =>
    a.analyze(Uint8List.fromList([1, 2, 3]), hint: hint, ja: true);

Future<AiErrorKind> kindOf(Future<MealEstimate> f) async {
  try {
    await f;
  } on AiException catch (e) {
    return e.kind;
  }
  fail('expected AiException');
}

void main() {
  test(
    'success: totals are sums of items and request is well formed',
    () async {
      late http.Request seen;
      final a = analyzer(
        MockClient((req) async {
          seen = req;
          return http.Response(
            reply(good),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      final est = await run(a, hint: '大盛り');
      expect(est.isFood, isTrue);
      expect(est.name, '鮭定食');
      expect(est.items.length, 2);
      expect(est.protein, 21.7);
      expect(est.fat, 6.7);
      expect(est.carbs, 55.8);
      expect(est.confidence, Confidence.high);

      expect(seen.url, OpenAiMealAnalyzer.endpoint);
      expect(seen.headers['Authorization'], 'Bearer sk-test');
      final body = jsonDecode(seen.body) as Map;
      expect(body['model'], 'gpt-4.1-mini');
      expect(body['response_format']['type'], 'json_schema');
      final user = (body['messages'] as List).last['content'] as List;
      expect(user.first['text'], contains('大盛り'));
      expect(
        user.last['image_url']['url'],
        startsWith('data:image/jpeg;base64,'),
      );
    },
  );

  test('analyzeText sends only the meal name (no image)', () async {
    late http.Request seen;
    final a = analyzer(
      MockClient((req) async {
        seen = req;
        return http.Response(
          reply(good),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    final est = await a.analyzeText('鮭定食 ご飯大盛り', ja: true);
    expect(est.protein, 21.7);
    final body = jsonDecode(seen.body) as Map;
    final msgs = body['messages'] as List;
    expect(msgs.first['content'], contains('from its name'));
    final user = msgs.last['content'] as List;
    expect(user.length, 1);
    expect(user.first['text'], contains('鮭定食 ご飯大盛り'));
    expect(jsonEncode(body), isNot(contains('image_url')));
  });

  test(
    'analyzeText: empty name and empty key do not call the network',
    () async {
      var called = false;
      final a = analyzer(
        MockClient((_) async {
          called = true;
          return http.Response('', 200);
        }),
      );
      expect(await kindOf(a.analyzeText('  ', ja: true)), AiErrorKind.notFood);
      final b = analyzer(
        MockClient((_) async {
          called = true;
          return http.Response('', 200);
        }),
        key: ' ',
      );
      expect(await kindOf(b.analyzeText('卵', ja: true)), AiErrorKind.noKey);
      expect(called, isFalse);
    },
  );

  test('empty key throws noKey without calling the network', () async {
    var called = false;
    final a = analyzer(
      MockClient((_) async {
        called = true;
        return http.Response('', 200);
      }),
      key: '  ',
    );
    expect(await kindOf(run(a)), AiErrorKind.noKey);
    expect(called, isFalse);
  });

  test('HTTP errors map to kinds', () async {
    Future<AiErrorKind> status(int s) => kindOf(
      run(
        analyzer(
          MockClient(
            (_) async => http.Response(
              jsonEncode({
                'error': {'message': 'nope'},
              }),
              s,
            ),
          ),
        ),
      ),
    );
    expect(await status(401), AiErrorKind.badKey);
    expect(await status(429), AiErrorKind.quota);
    expect(await status(400), AiErrorKind.badRequest);
    expect(await status(500), AiErrorKind.badRequest);
  });

  test('transport failure maps to network', () async {
    final a = analyzer(
      MockClient((_) async => throw http.ClientException('x')),
    );
    expect(await kindOf(run(a)), AiErrorKind.network);
  });

  test('malformed body maps to parse', () async {
    expect(
      await kindOf(
        run(analyzer(MockClient((_) async => http.Response('not json', 200)))),
      ),
      AiErrorKind.parse,
    );
    expect(
      await kindOf(
        run(
          analyzer(
            MockClient(
              (_) async => http.Response(
                jsonEncode({
                  'choices': [
                    {
                      'message': {'content': 'garbage'},
                    },
                  ],
                }),
                200,
              ),
            ),
          ),
        ),
      ),
      AiErrorKind.parse,
    );
  });

  test('not food is reported through isFood', () {
    final est = OpenAiMealAnalyzer.parseResponse(
      reply({
        'is_food': false,
        'name': '',
        'confidence': 'low',
        'note': '犬の写真',
        'items': [],
      }),
    );
    expect(est.isFood, isFalse);
    expect(est.items, isEmpty);
    expect(est.note, '犬の写真');
  });

  test('absurd values are clamped and negatives become zero', () {
    final est = OpenAiMealAnalyzer.parseResponse(
      reply({
        'is_food': true,
        'name': 'x',
        'confidence': 'weird',
        'note': '',
        'items': [
          {
            'name': 'a',
            'grams': 1e9,
            'protein_g': -5,
            'fat_g': 9999,
            'carbs_g': 1,
          },
        ],
      }),
    );
    expect(est.items.first.grams, 5000);
    expect(est.protein, 0);
    expect(est.fat, 500);
    expect(est.confidence, Confidence.medium);
  });
}
