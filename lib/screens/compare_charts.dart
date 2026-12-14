import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../data/models/taxonomy.dart';
import '../data/models/workout_session.dart';
import '../data/strength_calc.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';

/// One line in a comparison chart: a value per set number (1, 2, 3 ...).
/// A null value means "not recorded" (e.g. no RPE) and is simply skipped.
class CompareSeries {
  const CompareSeries({
    required this.label,
    required this.color,
    required this.values,
    this.dashed = false,
  });

  final String label;
  final Color color;
  final List<double?> values;
  final bool dashed;
}

String _fmtNum(double v, int decimals) {
  final s = v.toStringAsFixed(decimals);
  if (decimals > 0 && s.contains('.')) {
    return s.replaceFirst(RegExp(r'\.?0+$'), '');
  }
  return s;
}

double _niceStep(double raw, bool wholeOnly) {
  const steps = [0.5, 1.0, 2.0, 2.5, 5.0, 10.0, 20.0, 25.0, 50.0, 100.0];
  for (final s in steps) {
    if (wholeOnly && s < 1) continue;
    if (s >= raw) return s;
  }
  return 100;
}

/// Line chart that compares sets across this session / last time / best.
class CompareLineChart extends StatelessWidget {
  const CompareLineChart({
    super.key,
    required this.title,
    required this.series,
    this.decimals = 0,
    this.minSpan = 1,
    this.emptyText,
  });

  final String title;
  final List<CompareSeries> series;
  final int decimals;
  final double minSpan; // smallest y-range, so flat data is not exaggerated
  final String? emptyText;

  @override
  Widget build(BuildContext context) {
    // Only series that have at least one value are drawn.
    // Reversed so the first series (today) is painted last, on top of the
    // others when the values are identical.
    final drawn = [
      for (final s in series.reversed)
        if (s.values.any((v) => v != null)) s,
    ];
    final ys = [
      for (final s in drawn)
        for (final v in s.values)
          if (v != null) v,
    ];

    Widget body;
    double step = 1;
    if (drawn.isEmpty) {
      body = Center(
        child: Text(
          emptyText ?? '—',
          style: const TextStyle(fontSize: 12, color: AppTheme.textLight),
        ),
      );
    } else {
      var minY = ys.reduce((a, b) => a < b ? a : b);
      var maxY = ys.reduce((a, b) => a > b ? a : b);
      final span = maxY - minY;
      final pad = span * 0.25 < minSpan / 2 ? minSpan / 2 : span * 0.25;
      minY -= pad;
      maxY += pad;
      // Round the axis to "nice" steps so labels are distinct whole values.
      step = _niceStep((maxY - minY) / 3, decimals == 0);
      minY = (minY / step).floorToDouble() * step;
      maxY = (maxY / step).ceilToDouble() * step;
      final maxLen = drawn
          .map((s) => s.values.length)
          .reduce((a, b) => a > b ? a : b);
      final maxX = (maxLen < 2 ? 2 : maxLen).toDouble();
      final xStep = (maxX / 8).ceilToDouble();

      body = LineChart(
        LineChartData(
          minX: 1,
          maxX: maxX,
          minY: minY,
          maxY: maxY,
          gridData: FlGridData(
            drawVerticalLine: false,
            horizontalInterval: step,
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 34,
                interval: step,
                getTitlesWidget: (v, meta) => Text(
                  _fmtNum(v, decimals),
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppTheme.textMedium,
                  ),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 22,
                interval: xStep,
                getTitlesWidget: (v, meta) {
                  if (v != v.roundToDouble()) return const SizedBox();
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '${v.round()}',
                      style: const TextStyle(
                        fontSize: 10,
                        color: AppTheme.textMedium,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipItems: (touched) => [
                for (final s in touched)
                  LineTooltipItem(
                    '${drawn[s.barIndex].label}  ${_fmtNum(s.y, decimals == 0 ? 0 : 1)}',
                    TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      backgroundColor: drawn[s.barIndex].color.withValues(
                        alpha: 0.0,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          lineBarsData: [
            for (final s in drawn)
              LineChartBarData(
                spots: [
                  for (var i = 0; i < s.values.length; i++)
                    if (s.values[i] != null)
                      FlSpot((i + 1).toDouble(), s.values[i]!),
                ],
                isCurved: false,
                color: s.color,
                barWidth: s.dashed ? 2.5 : 3.5,
                dashArray: s.dashed ? [6, 4] : null,
                dotData: FlDotData(
                  show: true,
                  getDotPainter: (spot, p, bar, i) => FlDotCirclePainter(
                    radius: 3.5,
                    color: s.color,
                    strokeWidth: 1.5,
                    strokeColor: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        SizedBox(height: 150, child: body),
      ],
    );
  }
}

/// This session vs last time vs all-time best for one exercise:
/// weight, reps and RPE per set number.
class SetComparisonCharts extends StatelessWidget {
  const SetComparisonCharts({
    super.key,
    required this.today,
    required this.last,
    required this.best,
    required this.unit,
    required this.t,
  });

  final List<SetEntry> today; // working sets of the session in progress
  final LastPerformance? last;
  final LastPerformance? best;
  final WeightUnit unit;
  final Strings t;

  static const todayColor = AppTheme.primary;
  static const lastColor = Color(0xFFF59E0B);
  static const bestColor = Color(0xFF10B981);

  String _d(DateTime d) => '${d.month}/${d.day}';

  List<double?> _weights(List<SetEntry> s) => [
    for (final e in s) (kgToDisplay(e.weightKg, unit) * 10).round() / 10,
  ];
  List<double?> _reps(List<SetEntry> s) => [
    for (final e in s) e.reps.toDouble(),
  ];
  List<double?> _rpes(List<SetEntry> s) => [for (final e in s) e.rpe];

  @override
  Widget build(BuildContext context) {
    // If last time WAS the best session, show it once instead of two
    // identical lines on top of each other.
    final sameSession =
        last != null && best != null && last!.date == best!.date;

    final entries =
        <({String label, Color color, bool dashed, List<SetEntry> sets})>[
          (
            label: t.tr('今回', 'Today'),
            color: todayColor,
            dashed: false,
            sets: today,
          ),
          if (last != null)
            (
              label: sameSession
                  ? t.tr(
                      '前回・最高 (${_d(last!.date)})',
                      'Last & best (${_d(last!.date)})',
                    )
                  : t.tr('前回 (${_d(last!.date)})', 'Last (${_d(last!.date)})'),
              color: lastColor,
              dashed: false,
              sets: last!.sets,
            ),
          if (best != null && !sameSession)
            (
              label: t.tr('最高 (${_d(best!.date)})', 'Best (${_d(best!.date)})'),
              color: bestColor,
              dashed: true,
              sets: best!.sets,
            ),
        ];

    List<CompareSeries> build(List<double?> Function(List<SetEntry>) f) => [
      for (final e in entries)
        CompareSeries(
          label: e.label,
          color: e.color,
          dashed: e.dashed,
          values: f(e.sets),
        ),
    ];

    final u = unit.label;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t.tr('前回・最高との比較', 'Compare with last time and best'),
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          t.tr('横軸はセット番号(ウォームアップ除く)', 'X axis: set number (warm-ups excluded)'),
          style: const TextStyle(fontSize: 11, color: AppTheme.textMedium),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 14,
          runSpacing: 4,
          children: [
            for (final e in entries)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 18,
                    height: 4,
                    decoration: BoxDecoration(
                      color: e.color,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(e.label, style: const TextStyle(fontSize: 12)),
                ],
              ),
          ],
        ),
        if (last == null && best == null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              t.tr(
                '比較できる過去の記録はまだありません',
                'No earlier sessions to compare with yet',
              ),
              key: const Key('compare_no_history'),
              style: const TextStyle(fontSize: 12, color: AppTheme.textMedium),
            ),
          ),
        const SizedBox(height: 14),
        CompareLineChart(
          key: const Key('chart_weight'),
          title: '${t.tr('重さ', 'Weight')} ($u)',
          series: build(_weights),
          decimals: 1,
          minSpan: unit == WeightUnit.kg ? 5 : 10,
        ),
        const SizedBox(height: 18),
        CompareLineChart(
          key: const Key('chart_reps'),
          title: t.tr('回数', 'Reps'),
          series: build(_reps),
          minSpan: 2,
        ),
        const SizedBox(height: 18),
        CompareLineChart(
          key: const Key('chart_rpe'),
          title: 'RPE',
          series: build(_rpes),
          decimals: 1,
          minSpan: 1,
          emptyText: t.tr('RPEの記録がありません', 'No RPE recorded'),
        ),
      ],
    );
  }
}
