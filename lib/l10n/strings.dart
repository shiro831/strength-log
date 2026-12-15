import '../data/models/exercise_def.dart';
import '../data/models/taxonomy.dart';

/// Minimal bilingual strings for the strength-log screens.
class Strings {
  const Strings(this.ja);
  final bool ja;

  String _t(String jp, String en) => ja ? jp : en;

  /// Inline translation helper for one-off labels.
  String tr(String jp, String en) => ja ? jp : en;

  // generic
  String get cancel => _t('キャンセル', 'Cancel');
  String get delete => _t('削除', 'Delete');
  String get save => _t('保存', 'Save');
  String get add => _t('追加', 'Add');
  String get close => _t('閉じる', 'Close');

  // session
  String get startWorkout => _t('トレーニング開始', 'Start workout');
  String get resumeWorkout => _t('トレーニングを再開', 'Resume workout');
  String get inProgress => _t('進行中', 'In progress');
  String get workout => _t('トレーニング', 'Workout');
  String get finish => _t('終了', 'Finish');
  String get addExercise => _t('種目を追加', 'Add exercise');
  String get noExercisesYet =>
      _t('種目を追加して最初のセットを記録しましょう', 'Add an exercise to log your first set');
  String get weight => _t('重さ', 'Weight');
  String get reps => _t('レップ数', 'Reps');
  String get logSet => _t('セットを記録', 'Log set');
  String get warmup => _t('ウォームアップ', 'Warm-up');
  String get warmupShort => _t('W', 'W');
  String get rpe => 'RPE';
  String get rpeHint => _t('きつさ(任意)', 'Effort (optional)');
  String get lastTime => _t('前回', 'Last');
  String get noHistory => _t('前回の記録なし', 'No previous record');
  String get rest => _t('レスト', 'Rest');
  String get skip => _t('スキップ', 'Skip');
  String get restOver => _t('レスト終了', 'Rest over');
  String get sets => _t('セット', 'sets');
  String get volume => _t('総挙上量', 'Volume');
  String get duration => _t('時間', 'Time');
  String get removeExercise => _t('この種目を削除', 'Remove exercise');
  String get deleteSet => _t('このセットを削除', 'Delete set');
  String get newRecord => _t('自己ベスト更新!', 'New record!');
  String get bodyweightHint => _t(
    '自重種目: 0 = 自重のみ、マイナス = アシスト',
    'Bodyweight: 0 = bodyweight, negative = assisted',
  );

  String setLabel(int n) => _t('$nセット目', 'Set $n');
  String get discard => _t('破棄', 'Discard');
  String get discardTitle => _t('トレーニングを破棄しますか?', 'Discard this workout?');
  String get discardBody =>
      _t('記録したセットはすべて削除されます。', 'All sets you logged will be deleted.');
  String get finishTitle => _t('トレーニングを終了しますか?', 'Finish this workout?');
  String get finishEmpty => _t(
    'セットが記録されていないため、保存されません。',
    'No sets were logged, so nothing will be saved.',
  );
  String get keepGoing => _t('続ける', 'Keep going');
  String get leaveAndKeep => _t('閉じて続きは後で', 'Close and continue later');
  String get workoutSaved => _t('トレーニングを保存しました', 'Workout saved');
  String get summary => _t('お疲れさまでした', 'Workout complete');

  // picker
  String get chooseExercise => _t('種目を選ぶ', 'Choose exercise');
  String get search => _t('検索 (例: ベンチ)', 'Search (e.g. bench)');
  String get all => _t('すべて', 'All');
  String get noMatches => _t('見つかりません', 'No matches');
  String get createCustom => _t('カスタム種目を作成', 'Create custom exercise');
  String get nameJa => _t('名前(日本語)', 'Name (Japanese)');
  String get nameEn => _t('名前(英語)', 'Name (English)');
  String get nameRequired => _t('名前を入力してください', 'Enter a name');
  String get primaryMuscle => _t('主働筋', 'Primary muscle');
  String get equipment => _t('器具', 'Equipment');

  String muscle(Muscle m) => ja ? m.ja : m.en;
  String equip(Equipment e) => ja ? e.ja : e.en;

  /// Subtitle under an exercise name. Bodyweight lifts read
  /// "自重上半身 · 胸" instead of "胸 · 自重".
  String exerciseMeta(ExerciseDef e) {
    if (e.isBodyweight) {
      final g = e.primary.groupFor(bodyweight: true);
      if (g == MuscleGroup.bwUpper || g == MuscleGroup.bwLower) {
        return '${g.label(ja)} · ${muscle(e.primary)}';
      }
    }
    return '${muscle(e.primary)} · ${equip(e.equipment)}';
  }

  String minutesLabel(Duration d) {
    final m = d.inMinutes;
    return ja ? '$m分' : '$m min';
  }
}

String formatClock(Duration d) {
  final neg = d.isNegative;
  final t = d.abs();
  final h = t.inHours;
  final m = t.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = t.inSeconds.remainder(60).toString().padLeft(2, '0');
  final body = h > 0 ? '$h:$m:$s' : '${t.inMinutes}:$s';
  return neg ? '+$body' : body;
}

/// Formats a kg value for display in the user's unit without trailing zeros.
String formatWeight(double kg, WeightUnit unit) {
  final v = kgToDisplay(kg, unit);
  final rounded = (v * 100).round() / 100;
  if (rounded == rounded.roundToDouble()) return rounded.toStringAsFixed(0);
  return rounded
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

/// Bodyweight lifts store the ADDED load: 0 -> "BW", 15 -> "BW+15",
/// -10 (assisted) -> "BW-10". No unit suffix, the unit is a global setting.
String formatBodyweight(double kg, WeightUnit unit) {
  final v = kgToDisplay(kg, unit);
  final rounded = (v * 100).round() / 100;
  if (rounded == 0) return 'BW';
  final body = formatWeight(kg.abs(), unit);
  return rounded < 0 ? 'BW-$body' : 'BW+$body';
}
