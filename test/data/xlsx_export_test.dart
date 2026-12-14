import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_app/data/models/app_settings.dart';
import 'package:flutter_app/data/models/body_weight_entry.dart';
import 'package:flutter_app/data/models/exercise_def.dart';
import 'package:flutter_app/data/models/taxonomy.dart';
import 'package:flutter_app/data/models/workout_session.dart';
import 'package:flutter_app/data/xlsx_export.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('workbook has 3 sheets with the logged sets', () {
    final day = DateTime(2025, 12, 12, 18, 0);
    final bytes = buildTrainingWorkbook(
      sessions: [
        WorkoutSession(
          id: 's1',
          startedAt: day,
          endedAt: day.add(const Duration(minutes: 50)),
          exercises: [
            SessionExercise(
              exerciseId: 'bench_press',
              sets: [
                SetEntry(
                  weightKg: 40,
                  reps: 10,
                  isWarmup: true,
                  completedAt: day,
                ),
                SetEntry(weightKg: 80, reps: 5, rpe: 8.5, completedAt: day),
              ],
            ),
          ],
        ),
      ],
      exercises: {
        'bench_press': const ExerciseDef(
          id: 'bench_press',
          nameJa: 'ベンチプレス & <テスト>',
          nameEn: 'Bench Press',
          primary: Muscle.chest,
          equipment: Equipment.barbell,
        ),
      },
      bodyWeights: [BodyWeightEntry(id: 'b', date: day, kg: 72.5)],
      settings: const AppSettings(),
    );
    final z = ZipDecoder().decodeBytes(bytes);
    String read(String n) => utf8.decode(z.findFile(n)!.content as List<int>);
    expect(z.findFile('xl/worksheets/sheet3.xml'), isNotNull);
    expect(read('xl/workbook.xml'), contains('セット記録'));
    final sets = read('xl/worksheets/sheet1.xml');
    expect(sets, contains('&amp;'));
    expect(sets, contains('&lt;テスト&gt;'));
    expect(sets, contains('<v>80.0</v>'));
  });
}
