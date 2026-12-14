import 'package:flutter/material.dart';
import 'package:flutter_app/data/companion.dart';
import 'package:flutter_app/data/models/body_weight_entry.dart';
import 'package:flutter_app/data/models/workout_session.dart';
import 'package:flutter_app/l10n/strings.dart';
import 'package:flutter_app/screens/companion_card.dart';
import 'package:flutter_test/flutter_test.dart';

WorkoutSession ses(DateTime d, Map<String, List<(double, int)>> lifts) =>
    WorkoutSession(
      id: d.toIso8601String(),
      startedAt: d,
      endedAt: d.add(const Duration(minutes: 45)),
      exercises: [
        for (final e in lifts.entries)
          SessionExercise(
            exerciseId: e.key,
            sets: [
              for (final (w, r) in e.value)
                SetEntry(weightKg: w, reps: r, completedAt: d),
            ],
          ),
      ],
    );

BodyWeightEntry bw(double kg) =>
    BodyWeightEntry(id: 'b$kg', date: DateTime(2025, 12, 1), kg: kg);

void main() {
  final now = DateTime(2025, 12, 17, 20); // Wed

  test('no sessions: level 1, 0 xp, not tired', () {
    final c = CompanionState.from([], [], now);
    expect(c.xp, 0);
    expect(c.level, 1);
    expect(c.tired, isFalse);
    expect(c.stage, CompanionStage.rookie);
  });

  test('xp for one session: show-up + sets + volume + weekly bonus', () {
    // 3 sets x 100kg x 5 = 1500 volume -> 3 pts
    final s = ses(DateTime(2025, 12, 16, 18), {
      'bench_press': [(100, 5), (100, 5), (100, 5)],
    });
    // 20 + 3 + 3 + weekly 5
    expect(CompanionState.xpFor([s]), 31);
  });

  test('personal record bonus only when an earlier best exists', () {
    final a = ses(DateTime(2025, 12, 9, 18), {
      'bench_press': [(60, 5)],
    });
    final b = ses(DateTime(2025, 12, 16, 18), {
      'bench_press': [(70, 5)],
    });
    final base = CompanionState.xpFor([a]);
    final both = CompanionState.xpFor([a, b]);
    final withoutPr = ses(DateTime(2025, 12, 16, 18), {
      'bench_press': [(50, 5)],
    });
    expect(both - base - (CompanionState.xpFor([a, withoutPr]) - base), 15);
  });

  test('level thresholds follow 60 * L * (L-1) / 2', () {
    expect(CompanionState.xpToReach(1), 0);
    expect(CompanionState.xpToReach(2), 60);
    expect(CompanionState.xpToReach(3), 180);
  });

  test('stage by big-three total over body weight', () {
    List<WorkoutSession> lifts(double each) => [
      ses(DateTime(2025, 12, 16, 18), {
        'bench_press': [(each, 1)],
        'squat': [(each, 1)],
        'deadlift': [(each, 1)],
      }),
    ];
    // 3 x 80 = 240 / 80 = 3.0 -> athlete
    expect(
      CompanionState.from(lifts(80), [bw(80)], now).stage,
      CompanionStage.athlete,
    );
    // 3 x 79 = 237 / 80 = 2.96 -> rookie
    expect(
      CompanionState.from(lifts(79), [bw(80)], now).stage,
      CompanionStage.rookie,
    );
    // 3 x 120 = 360 / 80 = 4.5 -> buff
    final buff = CompanionState.from(lifts(120), [bw(80)], now);
    expect(buff.stage, CompanionStage.buff);
    expect(buff.nextStageRatio, isNull);
  });

  test('missing body weight assumes 70 kg', () {
    final c = CompanionState.from(
      [
        ses(DateTime(2025, 12, 16, 18), {
          'bench_press': [(70, 1)],
          'squat': [(70, 1)],
          'deadlift': [(70, 1)],
        }),
      ],
      [],
      now,
    );
    expect(c.bodyWeightKnown, isFalse);
    expect(c.liftRatio, closeTo(3.0, 0.001));
    expect(c.stage, CompanionStage.athlete);
  });

  test('tired after a skipped week, recovers after one workout, xp kept', () {
    final old1 = ses(DateTime(2025, 11, 25, 18), {
      'bench_press': [(60, 5)],
    });
    final old2 = ses(DateTime(2025, 12, 2, 18), {
      'bench_press': [(60, 5)],
    });
    final tired = CompanionState.from([old1, old2], [], now);
    expect(tired.tired, isTrue);

    final back = ses(DateTime(2025, 12, 16, 18), {
      'bench_press': [(60, 5)],
    });
    final fine = CompanionState.from([old1, old2, back], [], now);
    expect(fine.tired, isFalse);
    expect(fine.xp, greaterThanOrEqualTo(tired.xp)); // nothing subtracted
  });

  test('in-progress sessions give no xp', () {
    final p = WorkoutSession(
      id: 'p',
      startedAt: DateTime(2025, 12, 17, 10),
      exercises: [
        SessionExercise(
          exerciseId: 'bench_press',
          sets: [
            SetEntry(
              weightKg: 60,
              reps: 5,
              completedAt: DateTime(2025, 12, 17),
            ),
          ],
        ),
      ],
    );
    expect(CompanionState.from([p], [], now).xp, 0);
  });

  group('CompanionCard', () {
    Future<void> pump(WidgetTester tester, CompanionState s, String kind) =>
        tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: CompanionCard(state: s, kind: kind, t: Strings(true)),
            ),
          ),
        );

    testWidgets('shows happy cat at level 1', (tester) async {
      await pump(tester, CompanionState.from([], [], now), 'cat');
      expect(find.text('Lv.1'), findsOneWidget);
      expect(
        find.byKey(const Key('companion_image_cat_rookie')),
        findsOneWidget,
      );
    });

    testWidgets('shows tired dog when the streak is broken', (tester) async {
      final s = CompanionState.from(
        [
          ses(DateTime(2025, 11, 25, 18), {
            'bench_press': [(60, 5)],
          }),
        ],
        [],
        now,
      );
      await pump(tester, s, 'dog');
      expect(
        find.byKey(const Key('companion_image_dog_tired')),
        findsOneWidget,
      );
      expect(find.textContaining('元気がありません'), findsOneWidget);
    });
  });

  test('asset paths exist for every combination', () {
    for (final k in ['cat', 'dog']) {
      for (final st in CompanionStage.values) {
        expect(CompanionCard.assetFor(k, st, false), contains('${k}_'));
      }
      expect(
        CompanionCard.assetFor(k, CompanionStage.buff, true),
        endsWith('${k}_tired.png'),
      );
    }
  });
}
