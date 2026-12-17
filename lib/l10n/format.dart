import '../data/models/taxonomy.dart';
import 'strings.dart';

const _wdJa = ['月', '火', '水', '木', '金', '土', '日'];
const _wdEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _moEn = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String formatDate(DateTime d, bool ja, {bool withYear = false}) {
  final wd = (ja ? _wdJa : _wdEn)[d.weekday - 1];
  if (ja) {
    return '${withYear ? '${d.year}年' : ''}${d.month}月${d.day}日($wd)';
  }
  return '$wd, ${_moEn[d.month - 1]} ${d.day}${withYear ? ', ${d.year}' : ''}';
}

/// Compact date for tight spots: `12/17(水)` / `Wed 12/17`.
String formatDateShort(DateTime d, bool ja) {
  final wd = (ja ? _wdJa : _wdEn)[d.weekday - 1];
  return ja ? '${d.month}/${d.day}($wd)' : '$wd ${d.month}/${d.day}';
}

String formatTime(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String _group(String digits) =>
    digits.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

/// Volume (kg stored) in the user's unit, with thousands separators.
String formatVolume(double kg, WeightUnit unit) {
  final v = kgToDisplay(kg, unit).round();
  return '${v < 0 ? '-' : ''}${_group(v.abs().toString())} ${unit.label}';
}

/// "1:35" style rest/duration from seconds.
String formatSeconds(int sec) => formatClock(Duration(seconds: sec));

String formatSetLine(
  double kg,
  int reps,
  WeightUnit unit, {
  bool bodyweight = false,
  bool ja = true,
}) {
  if (!bodyweight) return '${formatWeight(kg, unit)} ${unit.label} × $reps';
  // Plain bodyweight: the reps are the achievement, so lead with them
  // instead of showing "0".
  if (kg == 0) return ja ? '$reps回' : '$reps reps';
  return '${formatBodyweight(kg, unit)} × $reps';
}

/// Summary for a block of working sets: bodyweight-only work is counted in
/// reps (never "0 kg"); anything with added load keeps the volume figure.
String formatSetsSummary({
  required int sets,
  required int reps,
  required double volumeKg,
  required WeightUnit unit,
  required bool ja,
  bool allBodyweight = false,
}) {
  final setsText = ja ? '$sets セット' : '$sets sets';
  if (allBodyweight && volumeKg == 0) {
    return '$setsText · ${ja ? '計$reps回' : '$reps reps total'}';
  }
  return '$setsText · ${formatVolume(volumeKg, unit)}';
}

/// "前回 18回 → 今回 20回 (+2)" style comparison of reps (null when there is
/// nothing to compare with).
String? formatRepsDelta({
  required int? lastReps,
  required int nowReps,
  required bool ja,
}) {
  if (lastReps == null) return null;
  final d = nowReps - lastReps;
  final sign = d > 0 ? '+$d' : (d < 0 ? '$d' : '±0');
  return ja
      ? '前回 $lastReps回 → 今回 $nowReps回 ($sign)'
      : 'Last $lastReps → now $nowReps ($sign)';
}
