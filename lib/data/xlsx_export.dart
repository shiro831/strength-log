import 'dart:typed_data';

import '../util/xlsx_writer.dart';
import 'models/app_settings.dart';
import 'models/body_weight_entry.dart';
import 'models/exercise_def.dart';
import 'models/taxonomy.dart';
import 'models/workout_session.dart';
import 'strength_calc.dart';

String _d(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String _hm(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

double _r(double v, [int digits = 1]) {
  final m = digits == 1 ? 10 : 100;
  return (v * m).round() / m;
}

/// Builds an Excel workbook of the whole training log.
/// Sheets: sets (one row per set), sessions (one row per workout), body weight.
/// Weights are written in the user's display unit.
Uint8List buildTrainingWorkbook({
  required List<WorkoutSession> sessions,
  required Map<String, ExerciseDef> exercises,
  required List<BodyWeightEntry> bodyWeights,
  Map<DateTime, int> steps = const {},
  required AppSettings settings,
}) {
  final ja = settings.isJa;
  String tr(String j, String e) => ja ? j : e;
  final u = settings.unit;
  final unit = u.label;

  // Oldest first reads naturally in a spreadsheet.
  final ordered = [...sessions]
    ..sort((a, b) => a.startedAt.compareTo(b.startedAt));

  final setRows = <List<Object?>>[];
  final sessionRows = <List<Object?>>[];
  for (final s in ordered) {
    var setCount = 0;
    var exCount = 0;
    for (final ex in s.exercises) {
      if (ex.sets.isEmpty) continue;
      exCount++;
      final def = exercises[ex.exerciseId];
      final name = def?.name(ja) ?? ex.exerciseId;
      var n = 0;
      for (final st in ex.sets) {
        if (!st.isWarmup) n++;
        setCount++;
        final e1 = st.isWarmup ? 0.0 : epley1RM(st.weightKg, st.reps);
        setRows.add([
          _d(s.startedAt),
          _hm(st.completedAt),
          name,
          def == null ? '' : (ja ? def.primary.ja : def.primary.en),
          def == null ? '' : (ja ? def.equipment.ja : def.equipment.en),
          st.isWarmup ? tr('ウォームアップ', 'Warm-up') : n,
          _r(kgToDisplay(st.weightKg, u), 2),
          st.reps,
          st.rpe,
          e1 > 0 ? _r(kgToDisplay(e1, u)) : null,
          st.isWarmup ? null : _r(kgToDisplay(st.volume, u)),
          st.plannedRestSec,
          ex.note.isEmpty ? null : ex.note,
        ]);
      }
    }
    sessionRows.add([
      _d(s.startedAt),
      _hm(s.startedAt),
      s.endedAt == null ? null : _hm(s.endedAt!),
      s.endedAt == null ? null : (s.duration().inSeconds / 60).round(),
      exCount,
      setCount,
      _r(kgToDisplay(s.totalVolumeKg, u)),
      s.note.isEmpty ? null : s.note,
    ]);
  }

  final bw = [...bodyWeights]..sort((a, b) => a.date.compareTo(b.date));

  return buildXlsx([
    XSheet(
      tr('セット記録', 'Sets'),
      [
        tr('日付', 'Date'),
        tr('時刻', 'Time'),
        tr('種目', 'Exercise'),
        tr('部位', 'Muscle'),
        tr('器具', 'Equipment'),
        tr('セット', 'Set'),
        tr('重量($unit)', 'Weight ($unit)'),
        tr('レップ数', 'Reps'),
        'RPE',
        tr('推定1RM($unit)', 'Est. 1RM ($unit)'),
        tr('ボリューム($unit)', 'Volume ($unit)'),
        tr('設定レスト(秒)', 'Planned rest (s)'),
        tr('メモ', 'Note'),
      ],
      setRows,
      widths: [12, 8, 24, 16, 12, 14, 12, 10, 8, 16, 16, 16, 20],
    ),
    XSheet(
      tr('セッション', 'Workouts'),
      [
        tr('日付', 'Date'),
        tr('開始', 'Start'),
        tr('終了', 'End'),
        tr('所要時間(分)', 'Duration (min)'),
        tr('種目数', 'Exercises'),
        tr('セット数', 'Sets'),
        tr('総ボリューム($unit)', 'Total volume ($unit)'),
        tr('メモ', 'Note'),
      ],
      sessionRows,
      widths: [12, 8, 8, 14, 10, 10, 20, 24],
    ),
    XSheet(
      tr('体重', 'Body weight'),
      [
        tr('日付', 'Date'),
        tr('体重($unit)', 'Weight ($unit)'),
        tr('体脂肪率(%)', 'Body fat (%)'),
      ],
      [
        for (final b in bw)
          [_d(b.date), _r(kgToDisplay(b.kg, u)), b.bodyFatPercent],
      ],
      widths: [12, 14, 14],
    ),
    if (steps.isNotEmpty)
      XSheet(
        tr('歩数', 'Steps'),
        [tr('日付', 'Date'), tr('歩数', 'Steps')],
        [
          for (final k in (steps.keys.toList()..sort())) [_d(k), steps[k]],
        ],
        widths: [12, 12],
      ),
  ]);
}
