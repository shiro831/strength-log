import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../data/models/taxonomy.dart';
import '../data/models/workout_session.dart';
import '../data/strength_calc.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';

String fmtNum(double v, int decimals) {
  final s = v.toStringAsFixed(decimals);
  if (decimals > 0 && s.contains('.')) {
    return s.replaceFirst(RegExp(r'\.?0+$'), '');
  }
  return s;
}

/// A y axis with exactly 4 equal intervals and "nice" round tick values.
/// Chart coordinates are 0..4, so two axes with different units can share one
/// chart: each value is mapped with [pos].
class ChartAxis {
  ChartAxis._(this.lo, this.step);

  final double lo;
  final double step;

  static const _steps = [
    0.5,
    1.0,
    2.0,
    2.5,
    5.0,
    10.0,
    20.0,
    25.0,
    50.0,
    100.0,
  ];

  factory ChartAxis.fit(
    List<double> values, {
    required double minSpan,
    bool whole = false,
  }) {
    var lo = values.reduce((a, b) => a < b ? a : b);
    var hi = values.reduce((a, b) => a > b ? a : b);
    final mid = (lo + hi) / 2;
    if (hi - lo < minSpan) {
      lo = mid - minSpan / 2;
      hi = mid + minSpan / 2;
    }
    final pad = (hi - lo) * 0.12;
    lo -= pad;
    hi += pad;
    for (final st in _steps) {
      if (whole && st < 1) continue;
      var l = (lo / st).floorToDouble() * st;
      if (l < 0 && lo >= 0) l = 0; // never invent negative reps / weights
      if (l + 4 * st >= hi) return ChartAxis._(l, st);
    }
    final l = (lo / 100).floorToDouble() * 100;
    return ChartAxis._(l, 100);
  }

  double pos(double v) => (v - lo) / step;
  double at(int i) => lo + i * step;
}

enum ChartMetric { weight, oneRm, reps }

enum _Which { today, last, best }

/// Everything for one drawn line: which metric, which session, its values per
/// set number (null = not recorded, skipped).
class _Line {
  _Line(this.metric, this.which, this.values);
  final ChartMetric metric;
  final _Which which;
  final List<double?> values;
}

/// ONE chart that shows weight, estimated 1RM and reps together for today / last time /
/// all-time best.
///
///  * colour = what is measured (weight blue, 1RM green, reps orange)
///  * line style + dot shape = which session (today solid + circle,
///    last time dashed + square, best dotted + cross)
///  * left axis = weight and 1RM (both kg/lb), right axis = reps
///  * the chips above switch each metric / session on and off
class SetComparisonCharts extends StatefulWidget {
  const SetComparisonCharts({
    super.key,
    required this.today,
    required this.last,
    required this.best,
    required this.unit,
    required this.t,
    this.repsOnly = false,
  });

  /// Plain bodyweight work: weight and 1RM would sit at 0, so only the reps
  /// line is shown at first (the chips can still switch the others on).
  final bool repsOnly;

  final List<SetEntry> today; // working sets of the session in progress
  final LastPerformance? last;
  final LastPerformance? best;
  final WeightUnit unit;
  final Strings t;

  static const weightColor = Color(0xFF0284C7);
  static const repsColor = Color(0xFFF59E0B);
  static const oneRmColor = Color(0xFF10B981);

  @override
  State<SetComparisonCharts> createState() => _SetComparisonChartsState();
}

class _SetComparisonChartsState extends State<SetComparisonCharts> {
  late final Set<ChartMetric> _metrics = widget.repsOnly
      ? {ChartMetric.reps}
      : {...ChartMetric.values};
  final Set<_Which> _sessions = {..._Which.values};

  Strings get t => widget.t;

  static Color _color(ChartMetric m) => switch (m) {
    ChartMetric.weight => SetComparisonCharts.weightColor,
    ChartMetric.reps => SetComparisonCharts.repsColor,
    ChartMetric.oneRm => SetComparisonCharts.oneRmColor,
  };

  String _metricShort(ChartMetric m) => switch (m) {
    ChartMetric.weight => t.tr('重さ', 'Weight'),
    ChartMetric.reps => t.tr('レップ数', 'Reps'),
    ChartMetric.oneRm => '1RM',
  };

  String _d(DateTime d) => '${d.month}/${d.day}';

  double? _val(ChartMetric m, SetEntry e) => switch (m) {
    ChartMetric.weight =>
      (kgToDisplay(e.weightKg, widget.unit) * 10).round() / 10,
    ChartMetric.reps => e.reps.toDouble(),
    // Epley estimate for this set (null when it is not meaningful).
    ChartMetric.oneRm => () {
      final v = epley1RM(e.weightKg, e.reps);
      return v <= 0 ? null : (kgToDisplay(v, widget.unit) * 10).round() / 10;
    }(),
  };

  @override
  Widget build(BuildContext context) {
    final last = widget.last;
    final best = widget.best;
    // If last time WAS the best session, draw it once.
    final merged = last != null && best != null && last.date == best.date;

    final sets = <_Which, List<SetEntry>>{
      _Which.today: widget.today,
      if (last != null) _Which.last: last.sets,
      if (best != null && !merged) _Which.best: best.sets,
    };

    final lastDate = last == null ? '' : _d(last.date);
    final bestDate = best == null ? '' : _d(best.date);
    String whichLabel(_Which w) => switch (w) {
      _Which.today => t.tr('今回', 'Today'),
      _Which.last =>
        merged
            ? t.tr('前回・最高 ($lastDate)', 'Last & best ($lastDate)')
            : t.tr('前回 ($lastDate)', 'Last ($lastDate)'),
      _Which.best => t.tr('最高 ($bestDate)', 'Best ($bestDate)'),
    };

    // Build every line, then keep the ones the user has switched on and that
    // actually contain data.
    final lines = <_Line>[
      for (final w in _Which.values.reversed) // today is painted last (on top)
        if (sets.containsKey(w) && _sessions.contains(w))
          for (final m in ChartMetric.values)
            if (_metrics.contains(m))
              _Line(m, w, [for (final e in sets[w]!) _val(m, e)]),
    ].where((l) => l.values.any((v) => v != null)).toList();

    final weightVals = [
      for (final l in lines)
        if (l.metric != ChartMetric.reps)
          for (final v in l.values)
            if (v != null) v,
    ];
    final rightVals = [
      for (final l in lines)
        if (l.metric == ChartMetric.reps)
          for (final v in l.values)
            if (v != null) v,
    ];
    final wAxis = weightVals.isEmpty
        ? null
        : ChartAxis.fit(
            weightVals,
            minSpan: widget.unit == WeightUnit.kg ? 5 : 10,
          );
    final rAxis = rightVals.isEmpty
        ? null
        : ChartAxis.fit(rightVals, minSpan: 4, whole: true);

    final maxLen = lines.isEmpty
        ? 2
        : lines.map((l) => l.values.length).reduce((a, b) => a > b ? a : b);
    final maxX = (maxLen < 2 ? 2 : maxLen).toDouble();

    Widget chip<T>(
      Set<T> set,
      T v,
      String label,
      Color color,
      Key key, {
      Widget? lead,
    }) {
      final on = set.contains(v);
      return FilterChip(
        key: key,
        selected: on,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        avatar: lead,
        label: Text(label, style: const TextStyle(fontSize: 12)),
        selectedColor: color.withValues(alpha: 0.14),
        side: BorderSide(
          color: on ? color : AppTheme.border,
          width: on ? 1.6 : 1,
        ),
        onSelected: (sel) => setState(() {
          if (sel) {
            set.add(v);
          } else if (set.length > 1) {
            set.remove(v); // keep at least one on
          }
        }),
      );
    }

    Widget sessionSample(_Which w) => SizedBox(
      width: 24,
      height: 10,
      child: CustomPaint(painter: _SamplePainter(w)),
    );

    Widget body;
    if (lines.isEmpty) {
      body = Center(
        child: Text(
          t.tr('表示できるデータがありません', 'Nothing to show'),
          style: const TextStyle(fontSize: 12, color: AppTheme.textLight),
        ),
      );
    } else {
      body = LineChart(
        LineChartData(
          minX: 0.5,
          maxX: maxX + 0.5,
          minY: 0,
          maxY: 4,
          gridData: const FlGridData(
            drawVerticalLine: false,
            horizontalInterval: 1,
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: wAxis != null,
                reservedSize: 38,
                interval: 1,
                getTitlesWidget: (v, meta) => Text(
                  fmtNum(wAxis!.at(v.round()), 1),
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: SetComparisonCharts.weightColor,
                  ),
                ),
              ),
            ),
            rightTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: rAxis != null,
                reservedSize: 30,
                interval: 1,
                getTitlesWidget: (v, meta) => Text(
                  fmtNum(rAxis!.at(v.round()), 1),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: SetComparisonCharts.repsColor,
                  ),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 22,
                interval: 0.5,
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
              fitInsideHorizontally: true,
              getTooltipColor: (_) => Colors.white,
              tooltipBorder: const BorderSide(color: AppTheme.border),
              getTooltipItems: (touched) => [
                for (final s in touched)
                  () {
                    final l = lines[s.barIndex];
                    final v = l.values[s.x.round() - 1];
                    final txt = v == null
                        ? ''
                        : fmtNum(v, l.metric == ChartMetric.reps ? 0 : 1);
                    return LineTooltipItem(
                      '${_metricShort(l.metric)} ${whichLabel(l.which).split(' ').first}  $txt',
                      TextStyle(
                        color: _color(l.metric),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    );
                  }(),
              ],
            ),
          ),
          lineBarsData: [
            for (final l in lines)
              LineChartBarData(
                spots: [
                  for (var i = 0; i < l.values.length; i++)
                    if (l.values[i] != null)
                      FlSpot(
                        (i + 1).toDouble(),
                        l.metric == ChartMetric.reps
                            ? rAxis!.pos(l.values[i]!)
                            : wAxis!.pos(l.values[i]!),
                      ),
                ],
                isCurved: false,
                color: _color(l.metric),
                barWidth: l.which == _Which.today ? 3.5 : 2.2,
                dashArray: switch (l.which) {
                  _Which.today => null,
                  _Which.last => [7, 4],
                  _Which.best => [2, 4],
                },
                dotData: FlDotData(
                  show: true,
                  getDotPainter: (spot, p, bar, i) => switch (l.which) {
                    _Which.today => FlDotCirclePainter(
                      radius: 4,
                      color: _color(l.metric),
                      strokeWidth: 1.5,
                      strokeColor: Colors.white,
                    ),
                    _Which.last => FlDotSquarePainter(
                      size: 7,
                      color: _color(l.metric),
                      strokeWidth: 1.5,
                      strokeColor: Colors.white,
                    ),
                    _Which.best => FlDotCrossPainter(
                      size: 8,
                      color: _color(l.metric),
                      width: 2,
                    ),
                  },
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
          t.tr('前回・最高との比較', 'Compare with last time and best'),
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          t.tr(
            '横軸はセット番号(ウォームアップ除く)。左軸=重さ・1RM(推定)、右軸=レップ数',
            'X: set number (no warm-ups). Left axis = weight & est. 1RM, right axis = reps',
          ),
          style: const TextStyle(fontSize: 11, color: AppTheme.textMedium),
        ),
        const SizedBox(height: 10),
        // What is measured (colour).
        Wrap(
          spacing: 6,
          runSpacing: 0,
          children: [
            for (final m in ChartMetric.values)
              chip(
                _metrics,
                m,
                _metricShort(m),
                _color(m),
                Key('toggle_${m.name}'),
                lead: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: _color(m),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 2),
        // Which session (line style).
        Wrap(
          spacing: 6,
          runSpacing: 0,
          children: [
            for (final w in _Which.values)
              if (sets.containsKey(w))
                chip(
                  _sessions,
                  w,
                  whichLabel(w),
                  AppTheme.deepBlue,
                  Key('toggle_${w.name}'),
                  lead: sessionSample(w),
                ),
          ],
        ),
        if (last == null && best == null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              t.tr(
                '比較できる過去の記録はまだありません',
                'No earlier sessions to compare with yet',
              ),
              key: const Key('compare_no_history'),
              style: const TextStyle(fontSize: 12, color: AppTheme.textMedium),
            ),
          ),
        const SizedBox(height: 10),
        SizedBox(key: const Key('chart_combined'), height: 260, child: body),
      ],
    );
  }
}

/// Tiny preview of a session's line style for the toggle chips.
class _SamplePainter extends CustomPainter {
  _SamplePainter(this.which);
  final _Which which;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = AppTheme.deepBlue
      ..strokeWidth = which == _Which.today ? 3 : 2
      ..strokeCap = StrokeCap.round;
    final y = size.height / 2;
    switch (which) {
      case _Which.today:
        canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
      case _Which.last:
        for (var x = 0.0; x < size.width; x += 8) {
          canvas.drawLine(
            Offset(x, y),
            Offset((x + 5).clamp(0, size.width), y),
            p,
          );
        }
      case _Which.best:
        for (var x = 0.0; x < size.width; x += 6) {
          canvas.drawLine(Offset(x, y), Offset(x + 1.5, y), p);
        }
    }
  }

  @override
  bool shouldRepaint(_SamplePainter old) => old.which != which;
}
