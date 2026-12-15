import 'package:flutter/material.dart';
import 'package:flutter_app/data/companion.dart';
import 'package:flutter_app/data/training_stats.dart';
import 'package:flutter_app/l10n/strings.dart';
import 'package:flutter_app/screens/companion_card.dart';
import 'package:flutter_app/screens/streak_card.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2025, 12, 17, 12);
  final stats = TrainingStats.from([], now);

  testWidgets('pace message is on the companion, not on the streak card', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                StreakCard(stats: stats, t: Strings(true), now: now),
                CompanionCard(
                  state: CompanionState.from([], [], now),
                  kind: 'dog',
                  t: Strings(true),
                  stats: stats,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final msg = find.byKey(const Key('streak_message'));
    expect(msg, findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('companion_card')),
        matching: msg,
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byKey(const Key('streak_card')), matching: msg),
      findsNothing,
    );
  });
}
