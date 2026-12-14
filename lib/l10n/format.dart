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
}) => bodyweight
    ? '${formatBodyweight(kg, unit)} × $reps'
    : '${formatWeight(kg, unit)} ${unit.label} × $reps';
