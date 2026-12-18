import 'package:flutter/material.dart';
import 'package:flutter_app/l10n/strings.dart';
import 'package:flutter_app/screens/history_calendar.dart';
import 'package:flutter_app/screens/steps_card.dart' show compactSteps;
import 'package:flutter_test/flutter_test.dart';

Widget cal({
  required Map<DateTime, int> steps,
  int? goal,
  ValueChanged<DateTime>? onEditSteps,
}) => MaterialApp(
  home: Scaffold(
    body: SingleChildScrollView(
      child: HistoryCalendar(
        trainedDays: {DateTime(2025, 6, 3)},
        t: Strings(true),
        month: DateTime(2025, 6, 1),
        onMonthChanged: (_) {},
        selected: null,
        onSelect: (_) {},
        now: DateTime(2025, 6, 10),
        steps: steps,
        stepsGoal: goal,
        onEditSteps: onEditSteps,
      ),
    ),
  ),
);

void main() {
  test('compactSteps', () {
    expect(compactSteps(850), '850');
    expect(compactSteps(1000), '1k');
    expect(compactSteps(8432), '8.4k');
    expect(compactSteps(12000), '12k');
    expect(compactSteps(12345), '12.3k');
  });

  testWidgets('every past count is drawn under its day, goal in green', (
    tester,
  ) async {
    await tester.pumpWidget(
      cal(
        steps: {
          DateTime(2025, 6, 2): 8432,
          DateTime(2025, 6, 3): 12000, // also a workout day
          DateTime(2025, 6, 4): 500,
        },
        goal: 8000,
      ),
    );
    expect(find.text('8.4k'), findsOneWidget);
    expect(find.text('12k'), findsOneWidget);
    expect(find.text('500'), findsOneWidget);
    Color colorOf(String text) =>
        tester.widget<Text>(find.text(text)).style!.color!;
    expect(colorOf('8.4k'), isNot(colorOf('500')));
    expect(find.textContaining('歩数平均'), findsOneWidget);
  });

  testWidgets('tap a past day or long-press edits its steps', (tester) async {
    final edited = <DateTime>[];
    await tester.pumpWidget(
      cal(steps: {DateTime(2025, 6, 2): 5000}, onEditSteps: edited.add),
    );
    await tester.tap(find.byKey(const Key('cal_day_5')));
    expect(edited, [DateTime(2025, 6, 5)]);
    await tester.longPress(find.byKey(const Key('cal_day_3'))); // trained day
    expect(edited.last, DateTime(2025, 6, 3));
    // future days are inert
    await tester.tap(find.byKey(const Key('cal_day_20')));
    await tester.longPress(find.byKey(const Key('cal_day_20')));
    expect(edited.length, 2);
  });

  testWidgets('without steps the calendar looks as before', (tester) async {
    await tester.pumpWidget(cal(steps: const {}));
    expect(find.byKey(const Key('cal_steps_hint')), findsNothing);
    expect(find.textContaining('歩数'), findsNothing);
  });
}
