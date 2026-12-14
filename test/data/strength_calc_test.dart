import 'package:flutter_app/data/exercise_library.dart';
import 'package:flutter_app/data/models/taxonomy.dart';
import 'package:flutter_app/data/models/workout_session.dart';
import 'package:flutter_app/data/strength_calc.dart';
import 'package:flutter_test/flutter_test.dart';

SetEntry set(double kg, int reps, DateTime at, {bool warmup = false}) =>
    SetEntry(weightKg: kg, reps: reps, completedAt: at, isWarmup: warmup);

WorkoutSession session(
  String id,
  DateTime start,
  Map<String, List<SetEntry>> byExercise, {
  bool finished = true,
}) => WorkoutSession(
  id: id,
  startedAt: start,
  endedAt: finished ? start.add(const Duration(hours: 1)) : null,
  exercises: [
    for (final e in byExercise.entries)
      SessionExercise(exerciseId: e.key, sets: e.value),
  ],
);

void main() {
  group('units', () {
    test('kg <-> lb round trip', () {
      final lb = kgToDisplay(100, WeightUnit.lb);
      expect(lb, closeTo(220.462, 0.001));
      expect(displayToKg(lb, WeightUnit.lb), closeTo(100, 1e-9));
      expect(kgToDisplay(60, WeightUnit.kg), 60);
    });
  });

  group('epley1RM', () {
    test('standard values', () {
      expect(epley1RM(100, 1), 100);
      expect(epley1RM(100, 5), closeTo(116.667, 0.001));
      expect(epley1RM(60, 10), closeTo(80, 1e-9));
    });
    test('returns 0 when not meaningful', () {
      expect(epley1RM(0, 5), 0);
      expect(epley1RM(-10, 5), 0); // assisted bodyweight
      expect(epley1RM(100, 0), 0);
      expect(epley1RM(100, 31), 0);
    });
  });

  group('week math', () {
    test('startOfWeek is Monday 00:00', () {
      // 2025-01-15 is a Wednesday
      expect(startOfWeek(DateTime(2025, 1, 15, 18, 30)), DateTime(2025, 1, 13));
      expect(startOfWeek(DateTime(2025, 1, 13)), DateTime(2025, 1, 13));
      // Sunday belongs to the week that started the previous Monday
      expect(startOfWeek(DateTime(2025, 1, 19, 23, 59)), DateTime(2025, 1, 13));
    });
  });

  group('session derived values', () {
    final t0 = DateTime(2025, 1, 15, 10);
    test('rest is derived from gaps; long breaks are excluded', () {
      final s = session('a', t0, {
        'bench_press': [
          set(60, 10, t0.add(const Duration(minutes: 1))),
          set(60, 10, t0.add(const Duration(minutes: 3))), // 120s gap
          set(60, 8, t0.add(const Duration(minutes: 4, seconds: 30))), // 90s
        ],
        'squat': [
          set(100, 5, t0.add(const Duration(minutes: 60))), // 55.5 min: break
        ],
      });
      expect(s.actualRestSeconds(), [120, 90]);
    });

    test('volume excludes warmups; duration uses start/end', () {
      final s = session('a', t0, {
        'bench_press': [
          set(20, 10, t0, warmup: true),
          set(60, 10, t0.add(const Duration(minutes: 2))),
        ],
      });
      expect(s.totalVolumeKg, 600);
      expect(s.totalSets, 2);
      expect(s.duration(), const Duration(hours: 1));
    });

    test('in-progress session reports elapsed time against now', () {
      final s = session('a', t0, {}, finished: false);
      expect(s.isInProgress, isTrue);
      expect(
        s.duration(now: t0.add(const Duration(minutes: 25))),
        const Duration(minutes: 25),
      );
    });
  });

  group('last performance and PRs', () {
    final d1 = DateTime(2025, 1, 6, 10);
    final d2 = DateTime(2025, 1, 13, 10);
    final history = [
      session('s1', d1, {
        'bench_press': [set(60, 10, d1), set(60, 8, d1)],
      }),
      session('s2', d2, {
        'bench_press': [
          set(40, 12, d2, warmup: true),
          set(65, 8, d2),
          set(70, 5, d2),
        ],
      }),
    ];

    test(
      'lastPerformance picks newest finished session, working sets only',
      () {
        final last = StrengthCalc.lastPerformance('bench_press', history)!;
        expect(last.date, d2);
        expect(last.sets.map((s) => s.weightKg), [65, 70]);
      },
    );

    test('lastPerformance ignores the in-progress session and excluded id', () {
      final live = session('live', DateTime(2025, 1, 20), {
        'bench_press': [set(100, 3, DateTime(2025, 1, 20))],
      }, finished: false);
      final last = StrengthCalc.lastPerformance('bench_press', [
        ...history,
        live,
      ])!;
      expect(last.date, d2);
      final excluded = StrengthCalc.lastPerformance(
        'bench_press',
        history,
        excludeSessionId: 's2',
      )!;
      expect(excluded.date, d1);
      expect(StrengthCalc.lastPerformance('squat', history), isNull);
    });

    test('PRs ignore warmups', () {
      final prs = StrengthCalc.prs('bench_press', history);
      expect(prs.bestWeightAtReps[8], 65);
      expect(prs.bestWeightAtReps[5], 70);
      expect(prs.bestWeightAtReps.containsKey(12), isFalse); // warmup only
      // 65x8 -> 82.33 beats 70x5 -> 81.67: the best e1RM is not always the
      // heaviest set, which is the whole point of tracking it.
      expect(prs.bestE1RM, closeTo(65 * (1 + 8 / 30), 1e-9));
      expect(prs.heaviest, 70);
    });

    test('brokenRecords flags a heavier set, never on first-ever history', () {
      final prs = StrengthCalc.prs('bench_press', history);
      expect(
        StrengthCalc.brokenRecords(set(72.5, 5, d2), prs),
        containsAll(['rep', 'e1rm']),
      );
      expect(StrengthCalc.brokenRecords(set(60, 5, d2), prs), isEmpty);
      expect(
        StrengthCalc.brokenRecords(set(80, 5, d2, warmup: true), prs),
        isEmpty,
      );
      // first time ever doing the lift: nothing to "break"
      expect(
        StrengthCalc.brokenRecords(set(50, 10, d2), ExercisePRs.empty),
        isEmpty,
      );
    });

    test('e1RM trend is oldest first', () {
      final trend = StrengthCalc.e1rmTrend('bench_press', history);
      expect(trend.length, 2);
      expect(trend.first.date, d1);
      expect(trend.last.e1rm, greaterThan(trend.first.e1rm));
    });
  });

  group('weekly aggregates', () {
    final defs = {for (final e in kBuiltInExercises) e.id: e};
    final mon = DateTime(2025, 1, 13);

    test(
      'primary counts 1/set and secondary 0.5/set, within the week only',
      () {
        final inWeek = session(
          'a',
          mon.add(const Duration(days: 1, hours: 10)),
          {
            'bench_press': [
              set(60, 10, mon),
              set(60, 10, mon),
              set(20, 10, mon, warmup: true),
            ],
          },
        );
        final nextWeek = session('b', mon.add(const Duration(days: 8)), {
          'bench_press': [set(60, 10, mon)],
        });
        final out = StrengthCalc.weeklySetsPerMuscle(
          [inWeek, nextWeek],
          defs,
          mon,
        );
        expect(out[Muscle.chest], 2);
        expect(out[Muscle.triceps], 1); // 2 sets * 0.5
        expect(out[Muscle.shoulders], 1);
        expect(out.containsKey(Muscle.back), isFalse);
      },
    );

    test('unknown exercise id is skipped, not a crash', () {
      final s = session('a', mon, {
        'deleted_custom': [set(10, 10, mon)],
      });
      expect(StrengthCalc.weeklySetsPerMuscle([s], defs, mon), isEmpty);
    });

    test('weekly volume and training days', () {
      final a = session('a', mon.add(const Duration(hours: 9)), {
        'squat': [set(100, 5, mon)],
      });
      final b = session('b', mon.add(const Duration(days: 2)), {
        'squat': [set(100, 5, mon)],
      });
      final vol = StrengthCalc.weeklyVolume([a, b]);
      expect(vol.length, 1);
      expect(vol.first.volumeKg, 1000);
      expect(StrengthCalc.trainingDaysInWeek([a, b], mon), 2);
    });
  });

  group('library integrity', () {
    test('ids are unique and library is bilingual', () {
      final ids = kBuiltInExercises.map((e) => e.id).toList();
      expect(ids.toSet().length, ids.length);
      expect(ids.length, greaterThanOrEqualTo(60));
      for (final e in kBuiltInExercises) {
        expect(e.nameJa.trim(), isNotEmpty, reason: e.id);
        expect(e.nameEn.trim(), isNotEmpty, reason: e.id);
        expect(e.defaultRestSec, inInclusiveRange(30, 300), reason: e.id);
        expect(e.secondary.contains(e.primary), isFalse, reason: e.id);
      }
    });

    test('every muscle has at least one exercise', () {
      for (final m in Muscle.values) {
        expect(
          kBuiltInExercises.any((e) => e.primary == m),
          isTrue,
          reason: m.id,
        );
      }
    });

    test('search matches Japanese, English and aliases', () {
      final bench = kBuiltInById['bench_press']!;
      expect(bench.matches('ベンチ'), isTrue);
      expect(bench.matches('bench'), isTrue);
      expect(bench.matches('BP'), isTrue);
      expect(bench.matches('スクワット'), isFalse);
      expect(bench.matches(''), isTrue);
    });
  });

  group('bestPerformance', () {
    final d1 = DateTime(2025, 1, 1);
    final d2 = DateTime(2025, 1, 8);
    final d3 = DateTime(2025, 1, 15);

    test('returns the whole session that holds the best e1RM', () {
      final sessions = [
        session('a', d1, {
          'squat': [set(100, 5, d1), set(90, 5, d1)],
        }),
        session('b', d2, {
          'squat': [set(80, 8, d2), set(80, 8, d2)],
        }),
        session('c', d3, {
          'squat': [set(60, 10, d3)],
        }),
      ];
      final best = StrengthCalc.bestPerformance('squat', sessions)!;
      expect(best.date, d1);
      expect(best.sets.length, 2);
    });

    test('ignores warm-ups, unfinished sessions and other exercises', () {
      final sessions = [
        session('a', d1, {
          'squat': [set(200, 5, d1, warmup: true), set(60, 5, d1)],
        }),
        session('b', d2, {
          'squat': [set(150, 5, d2)],
        }, finished: false),
        session('c', d3, {
          'bench': [set(150, 5, d3)],
        }),
      ];
      final best = StrengthCalc.bestPerformance('squat', sessions)!;
      expect(best.date, d1);
      expect(StrengthCalc.bestPerformance('deadlift', sessions), isNull);
    });

    test('bodyweight sets with no added load are ranked by reps', () {
      final sessions = [
        session('a', d1, {
          'pullup': [set(0, 8, d1)],
        }),
        session('b', d2, {
          'pullup': [set(0, 12, d2)],
        }),
      ];
      expect(StrengthCalc.bestPerformance('pullup', sessions)!.date, d2);
    });
  });

  group('oneRepMax', () {
    final d1 = DateTime(2025, 1, 1);
    final d2 = DateTime(2025, 1, 8);
    final hist = [
      session('a', d1, {
        'squat': [
          set(100, 1, d1),
          set(90, 5, d1),
          set(150, 1, d1, warmup: true),
        ],
      }),
      session('b', d2, {
        'squat': [set(110, 1, d2)],
      }, finished: false),
    ];

    test('uses only finished history, 1-rep sets and no warm-ups', () {
      final r = StrengthCalc.oneRepMax('squat', hist, const []);
      expect(r.actualKg, 100);
      expect(r.todayKg, isNull);
      expect(r.hasActual, isTrue);
    });

    test("today's single raises it in real time", () {
      final today = [set(105, 1, d2), set(80, 5, d2)];
      final r = StrengthCalc.oneRepMax('squat', hist, today);
      expect(r.actualKg, 105);
      expect(r.todayKg, 105);
    });

    test('lighter single today does not lower the all-time best', () {
      final r = StrengthCalc.oneRepMax('squat', hist, [set(95, 1, d2)]);
      expect(r.actualKg, 100);
      expect(r.todayKg, 95);
    });

    test('no single ever: actual is null, estimate is still given', () {
      final r = StrengthCalc.oneRepMax(
        'bench',
        [
          session('c', d1, {
            'bench': [set(60, 10, d1)],
          }),
        ],
        [set(62.5, 8, d2)],
      );
      expect(r.actualKg, isNull);
      // history 60x10 -> 80.0 beats today's 62.5x8 -> 79.17
      expect(r.estimatedKg, closeTo(80, 1e-9));
    });
  });
}
