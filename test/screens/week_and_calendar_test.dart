import 'package:flutter/material.dart';
import 'package:flutter_app/data/models/taxonomy.dart';
import 'package:flutter_app/data/models/workout_session.dart';
import 'package:flutter_app/data/training_stats.dart';
import 'package:flutter_app/l10n/strings.dart';
import 'package:flutter_app/screens/history_calendar.dart';
import 'package:flutter_app/screens/streak_card.dart';
import 'package:flutter_test/flutter_test.dart';

WorkoutSession ses(DateTime d) => WorkoutSession(
  id: d.toIso8601String(),
  startedAt: d,
  endedAt: d.add(const Duration(minutes: 40)),
);

void main() {
  final now = DateTime(2025, 12, 17, 20); // Wed

  testWidgets('week strip: Mon..Sun, flames on trained days, today marked', (
    tester,
  ) async {
    final sessions = [ses(DateTime(2025, 12, 15, 9)), ses(now)];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StreakCard(
              stats: TrainingStats.from(sessions, now),
              t: const Strings(true),
              now: now,
            ),
          ),
        ),
      ),
    );
    for (final d in ['月', '火', '水', '木', '金', '土', '日']) {
      expect(find.text(d), findsOneWidget);
    }
    Finder flame(int i) => find.descendant(
      of: find.byKey(Key('week_day_$i')),
      matching: find.byIcon(Icons.local_fire_department),
    );
    expect(flame(0), findsOneWidget); // Mon
    expect(flame(1), findsNothing); // Tue
    expect(flame(2), findsOneWidget); // Wed (today, trained)
    expect(find.text('16'), findsOneWidget); // Tue date number
  });

  testWidgets('calendar: flames, month nav, tap filters, no future month', (
    tester,
  ) async {
    DateTime? picked;
    var month = DateTime(2025, 12, 1);
    final days = {DateTime(2025, 12, 12), DateTime(2025, 11, 30)};
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (context, setState) => HistoryCalendar(
                trainedDays: days,
                t: const Strings(true),
                month: month,
                onMonthChanged: (m) => setState(() => month = m),
                selected: null,
                onSelect: (d) => picked = d,
                now: now,
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('2025年12月'), findsOneWidget);
    expect(find.text('トレーニング 1日'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('cal_day_12')),
        matching: find.byIcon(Icons.local_fire_department),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('cal_day_12')));
    expect(picked, DateTime(2025, 12, 12));
    picked = null;
    await tester.tap(find.byKey(const Key('cal_day_13'))); // untrained
    expect(picked, isNull);

    // next month is disabled on the current month
    final next = tester.widget<IconButton>(find.byKey(const Key('cal_next')));
    expect(next.onPressed, isNull);

    await tester.tap(find.byKey(const Key('cal_prev')));
    await tester.pump();
    expect(find.text('2025年11月'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('cal_day_30')),
        matching: find.byIcon(Icons.local_fire_department),
      ),
      findsOneWidget,
    );
  });

  testWidgets('muscle labels show under the flames (week strip + calendar)', (
    tester,
  ) async {
    final sessions = [ses(DateTime(2025, 12, 15, 9)), ses(now)];
    final muscles = {
      DateTime(2025, 12, 15): [MuscleGroup.chest],
      DateTime(2025, 12, 17): [MuscleGroup.back, MuscleGroup.arms],
    };
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                StreakCard(
                  stats: TrainingStats.from(sessions, now),
                  t: const Strings(true),
                  now: now,
                  muscles: muscles,
                ),
                HistoryCalendar(
                  trainedDays: {DateTime(2025, 12, 12)},
                  muscles: {
                    DateTime(2025, 12, 12): [MuscleGroup.legs],
                  },
                  t: const Strings(true),
                  month: DateTime(2025, 12, 1),
                  onMonthChanged: (_) {},
                  selected: null,
                  onSelect: (_) {},
                  now: now,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('胸'), findsOneWidget);
    expect(find.text('背中·腕'), findsOneWidget);
    expect(find.text('脚'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('week strip shows planned days (today onward) with body parts', (
    tester,
  ) async {
    final sessions = [ses(DateTime(2025, 12, 15, 9))];
    final planned = {
      DateTime(2025, 12, 16): [MuscleGroup.legs], // past, not trained: hidden
      DateTime(2025, 12, 18): [MuscleGroup.back],
      DateTime(2025, 12, 20): [MuscleGroup.chest, MuscleGroup.arms],
    };
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StreakCard(
              stats: TrainingStats.from(sessions, now),
              t: const Strings(true),
              now: now,
              planned: planned,
            ),
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('week_planned_icon')), findsNWidgets(2));
    expect(find.byKey(const Key('week_muscle_18')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('week_muscle_18')),
        matching: find.textContaining('背'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('week_day_1')),
        matching: find.byKey(const Key('week_planned_icon')),
      ),
      findsNothing,
    );
  });
}
