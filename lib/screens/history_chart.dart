import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../data/models/taxonomy.dart';
import '../data/models/workout_session.dart';
import '../data/strength_calc.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';
import 'compare_charts.dart';

/// "過去の記録": one line chart per set number. The x axis is the date of each
/// session, oldest on the left and TODAY on the far right. Tabs switch between
/// set 1, set 2, ... Weight and estimated 1RM share the left axis, reps use the
/// right axis.
class SetHistoryChart extends StatefulWidget {
  const SetHistoryChart({
    super.key,
    required this.past,
    required this.today,
    required this.unit,
    required this.t,
    this.maxSessions = 12,
  });

  /// Finished sessions, oldest first.
  final List<LastPerformance> past;

  /// Working sets of the session in progress.
  final List<SetEntry> today;
  final WeightUnit unit;
  final Strings t;
  final int maxSessions;

  @override
  State<SetHistoryChart> createState() => _SetHistoryChartState();
}

class _SetHistoryChartState extends State<SetHistoryChart> {
  int _set = 0; // zero based set number
  final Set<ChartMetric> _metrics = {...ChartMetric.values};

  Strings get t => widget.t;

  static Color _color(ChartMetric m) => switch (m) {
    ChartMetric.weight => SetComparisonCharts.weightColor,
    ChartMetric.oneRm => SetComparisonCharts.oneRmColor,
    ChartMetric.reps => SetComparisonCharts.repsColor,
  };

  String _name(ChartMetric m) => switch (m) {
    ChartMetric.weight => t.tr('重さ', 'Weight'),
    ChartMetric.oneRm => '1RM',
    ChartMetric.reps => t.tr('レップ数', 'Reps'),
  };

  double? _val(ChartMetric m, SetEntry? e) {
    if (e == null) return null;
    double disp(double kg) => (kgToDisplay(kg, widget.unit) * 10).round() / 10;
    return switch (m) {
      ChartMetric.weight => disp(e.weightKg),
      ChartMetric.reps => e.reps.toDouble(),
      ChartMetric.oneRm => () {
        final v = epley1RM(e.weightKg, e.reps);
        return v <= 0 ? null : disp(v);
      }(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final past = widget.past.length > widget.maxSessions
        ? widget.past.sublist(widget.past.length - widget.maxSessions)
        : widget.past;
    // columns: every past session, then today
    final cols = <List<SetEntry>>[for (final p in past) p.sets, widget.today];
    final n = cols.length;
    final maxSets = cols.map((c) => c.length).fold<int>(0, math.max);
    final setCount = math.max(1, maxSets);
    final setIdx = _set.clamp(0, setCount - 1);

    SetEntry? at(int col) {
      final c = cols[col];
      return setIdx < c.length ? c[setIdx] : null;
    }

    final lines = <ChartMetric, List<double?>>{
      for (final m in ChartMetric.values)
        if (_metrics.contains(m))
          m: [for (var i = 0; i < n; i++) _val(m, at(i))],
    };
    final leftVals = [
      for (final e in lines.entries)
        if (e.key != ChartMetric.reps)
          for (final v in e.value)
            if (v != null) v,
    ];
    final rightVals = [
      for (final e in lines.entries)
        if (e.key == ChartMetric.reps)
          for (final v in e.value)
            if (v != null) v,
    ];
    final lAxis = leftVals.isEmpty
        ? null
        : ChartAxis.fit(
            leftVals,
            minSpan: widget.unit == WeightUnit.kg ? 5 : 10,
          );
    final rAxis = rightVals.isEmpty
        ? null
        : ChartAxis.fit(rightVals, minSpan: 4, whole: true);
    final hasData = lines.values.any((l) => l.any((v) => v != null));

    String dateLabel(int col) {
      if (col == n - 1) return t.tr('本日', 'Today');
      final d = past[col].date;
      return '${d.month}/${d.day}';
    }

    final step = math.max(1, (n / 6).ceil());

    Widget chip(ChartMetric m) {
      final on = _metrics.contains(m);
      final c = _color(m);
      return FilterChip(
        key: Key('hist_toggle_${m.name}'),
        selected: on,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        avatar: Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        ),
        label: Text(_name(m), style: const TextStyle(fontSize: 12)),
        selectedColor: c.withValues(alpha: 0.14),
        side: BorderSide(color: on ? c : AppTheme.border, width: on ? 1.6 : 1),
        onSelected: (sel) => setState(() {
          if (sel) {
            _metrics.add(m);
          } else if (_metrics.length > 1) {
            _metrics.remove(m);
          }
        }),
      );
    }

    final body = !hasData
        ? Center(
            child: Text(
              t.tr('このセット番号の記録はまだありません', 'No data for this set yet'),
              key: const Key('hist_empty'),
              style: const TextStyle(fontSize: 12, color: AppTheme.textLight),
            ),
          )
        : LineChart(
            LineChartData(
              minX: -0.4,
              maxX: (n - 1) + 0.4,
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
                    showTitles: lAxis != null,
                    reservedSize: 38,
                    interval: 1,
                    getTitlesWidget: (v, meta) => Text(
                      fmtNum(lAxis!.at(v.round()), 1),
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
                      style: const TextStyle(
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
                    reservedSize: 24,
                    interval: 1,
                    getTitlesWidget: (v, meta) {
                      if (v != v.roundToDouble()) return const SizedBox();
                      final i = v.round();
                      if (i < 0 || i >= n) return const SizedBox();
                      if ((n - 1 - i) % step != 0) return const SizedBox();
                      final isToday = i == n - 1;
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          dateLabel(i),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: isToday
                                ? FontWeight.w800
                                : FontWeight.w400,
                            color: isToday
                                ? AppTheme.primary
                                : AppTheme.textMedium,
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
                  getTooltipItems: (touched) {
                    final keys = lines.keys.toList();
                    return [
                      for (final s in touched)
                        () {
                          final m = keys[s.barIndex];
                          final v = lines[m]![s.x.round()];
                          return LineTooltipItem(
                            '${dateLabel(s.x.round())}  ${_name(m)} '
                            '${v == null ? '' : fmtNum(v, m == ChartMetric.reps ? 0 : 1)}',
                            TextStyle(
                              color: _color(m),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          );
                        }(),
                    ];
                  },
                ),
              ),
              lineBarsData: [
                for (final e in lines.entries)
                  LineChartBarData(
                    spots: [
                      for (var i = 0; i < n; i++)
                        if (e.value[i] != null)
                          FlSpot(
                            i.toDouble(),
                            e.key == ChartMetric.reps
                                ? rAxis!.pos(e.value[i]!)
                                : lAxis!.pos(e.value[i]!),
                          ),
                    ],
                    isCurved: false,
                    color: _color(e.key),
                    barWidth: 2.6,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (spot, p, bar, i) => FlDotCirclePainter(
                        // today = the big dot on the far right
                        radius: spot.x.round() == n - 1 ? 5 : 3.5,
                        color: _color(e.key),
                        strokeWidth: 1.5,
                        strokeColor: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // set tabs
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < setCount; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    key: Key('hist_set_$i'),
                    label: Text(t.tr('${i + 1}セット目', 'Set ${i + 1}')),
                    selected: i == setIdx,
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() => _set = i),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          t.tr(
            '横軸は日付(右端が本日)。左軸=重さ・1RM(推定)、右軸=レップ数',
            'X: date (right = today). Left = weight & est. 1RM, right = reps',
          ),
          style: const TextStyle(fontSize: 11, color: AppTheme.textMedium),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          children: [for (final m in ChartMetric.values) chip(m)],
        ),
        const SizedBox(height: 10),
        SizedBox(key: const Key('chart_history'), height: 260, child: body),
        if (past.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              t.tr('過去の記録はまだありません', 'No earlier sessions yet'),
              key: const Key('hist_no_past'),
              style: const TextStyle(fontSize: 11, color: AppTheme.textMedium),
            ),
          ),
      ],
    );
  }
}
