// Basic widget tests for the FitFlow fitness tracking app.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/models/workout_record.dart';

void main() {
  group('WorkoutRecord model', () {
    test('exposes human readable type name and emoji', () {
      final record = WorkoutRecord(
        id: 'w1',
        date: DateTime(2025, 1, 1),
        workoutType: 'cardio',
        exercises: const [],
        durationMinutes: 30,
        caloriesBurned: 250,
      );

      expect(record.workoutTypeName, 'Cardio');
      expect(record.workoutTypeEmoji, isNotEmpty);
      expect(record.durationMinutes, 30);
      expect(record.caloriesBurned, 250);
    });
  });

  testWidgets('renders a workout summary tile', (WidgetTester tester) async {
    final record = WorkoutRecord(
      id: 'w2',
      date: DateTime(2025, 2, 3),
      workoutType: 'strength',
      exercises: const [],
      durationMinutes: 45,
      caloriesBurned: 320,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListTile(
            leading: Text(record.workoutTypeEmoji),
            title: Text(record.workoutTypeName),
            subtitle: Text('${record.durationMinutes} min'),
          ),
        ),
      ),
    );

    expect(find.text(record.workoutTypeName), findsOneWidget);
    expect(find.text('45 min'), findsOneWidget);
  });
}
