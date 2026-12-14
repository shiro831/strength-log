import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../data/energy.dart';
import '../data/models/meal.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';

const Color kProteinColor = AppTheme.primary;
const Color kFatColor = AppTheme.warningAmber;
const Color kCarbColor = AppTheme.successGreen;

const Color kBasalColor = Color(0xFF94A3B8);
const Color kDailyColor = Color(0xFFCBD5E1);
const Color kTrainingColor = Color(0xFF0F766E);
const Color kIntakeColor = Color(0xFF6366F1);

String kcalText(num v) => v.round().toString().replaceAllMapped(
  RegExp(r'(\d)(?=(\d{3})+$)'),
  (m) => '${m[1]},',
);

Widget _legend(Color c, String label, {bool line = false}) => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    Container(
      width: line ? 14 : 10,
      height: line ? 3 : 10,
      decoration: BoxDecoration(
        color: c,
        borderRadius: BorderRadius.circular(line ? 2 : 3),
      ),
    ),
    const SizedBox(width: 5),
    Text(
      label,
      style: const TextStyle(color: AppTheme.textMedium, fontSize: 11),
    ),
  ],
);

class _Card extends StatelessWidget {
  const _Card({super.key, required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    decoration: AppTheme.cardDecoration(),
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

/// Donut of where the day's energy came from (protein / fat / carbs).
class MacroDonutCard extends StatelessWidget {
  const MacroDonutCard({super.key, required this.total, required this.t});
  final MacroTotals total;
  final Strings t;

  @override
  Widget build(BuildContext context) {
    final share = total.energyShare;
    final empty = total.kcal <= 0;
    Widget row(
      String k,
      String letter,
      String label,
      double g,
      double s,
      Color c,
    ) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: c, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '$letter  $label',
                style: const TextStyle(fontSize: 13),
              ),
            ),
            Text(
              '${formatGrams(g)}g',
              key: Key('donut_g_$k'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            SizedBox(
              width: 46,
              child: Text(
                empty ? '-' : '${(s * 100).round()}%',
                key: Key('donut_pct_$k'),
                textAlign: TextAlign.right,
                style: const TextStyle(
                  color: AppTheme.textMedium,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return _Card(
      key: const Key('macro_donut'),
      title: t.tr('PFCバランス(エネルギー比)', 'PFC balance (share of energy)'),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            height: 120,
            child: Stack(
              alignment: Alignment.center,
              children: [
                PieChart(
                  PieChartData(
                    sectionsSpace: empty ? 0 : 2,
                    centerSpaceRadius: 38,
                    startDegreeOffset: -90,
                    sections: empty
                        ? [
                            PieChartSectionData(
                              value: 1,
                              color: AppTheme.border,
                              radius: 18,
                              showTitle: false,
                            ),
                          ]
                        : [
                            for (final e in [
                              (share.p, kProteinColor),
                              (share.f, kFatColor),
                              (share.c, kCarbColor),
                            ])
                              if (e.$1 > 0)
                                PieChartSectionData(
                                  value: e.$1,
                                  color: e.$2,
                                  radius: 18,
                                  showTitle: false,
                                ),
                          ],
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      kcalText(total.kcal),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                    const Text(
                      'kcal',
                      style: TextStyle(
                        color: AppTheme.textMedium,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              children: [
                row(
                  'p',
                  'P',
                  t.tr('タンパク質', 'Protein'),
                  total.protein,
                  share.p,
                  kProteinColor,
                ),
                row('f', 'F', t.tr('脂質', 'Fat'), total.fat, share.f, kFatColor),
                row(
                  'c',
                  'C',
                  t.tr('炭水化物', 'Carbs'),
                  total.carbs,
                  share.c,
                  kCarbColor,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One day: how much was eaten against the estimated expenditure.
class EnergyBalanceCard extends StatelessWidget {
  const EnergyBalanceCard({
    super.key,
    required this.intakeKcal,
    required this.energy,
    required this.isToday,
    required this.onSetup,
    required this.t,
  });
  final double intakeKcal;

  /// Null while the profile or body weight is missing.
  final DayEnergy? energy;
  final bool isToday;
  final VoidCallback onSetup;
  final Strings t;

  @override
  Widget build(BuildContext context) {
    final title = t.tr('摂取カロリー vs 推定消費', 'Intake vs estimated expenditure');
    final e = energy;
    if (e == null) {
      return _Card(
        key: const Key('energy_card'),
        title: title,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t.tr(
                '性別・年齢・身長・体重を入れると、1日の消費カロリーを推定して、食べた量と比べられます。',
                'Enter sex, age, height and weight to estimate daily expenditure and compare it with what you ate.',
              ),
              style: const TextStyle(color: AppTheme.textMedium, fontSize: 13),
            ),
            const SizedBox(height: 10),
            FilledButton.tonalIcon(
              key: const Key('energy_setup'),
              onPressed: onSetup,
              icon: const Icon(Icons.tune),
              label: Text(t.tr('身体情報を入力', 'Enter body data')),
            ),
          ],
        ),
      );
    }

    final total = e.total;
    final scale = math.max(math.max(intakeKcal, total), 1);
    final diff = intakeKcal - total;
    final pct = total <= 0 ? 0 : (intakeKcal / total * 100).round();
    final over = diff > 0;

    Widget bar(List<(double, Color)> parts, {Key? key}) => ClipRRect(
      key: key,
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 22,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final p in parts)
              if (p.$1 > 0)
                Expanded(
                  flex: math.max(1, (p.$1 / scale * 1000).round()),
                  child: ColoredBox(color: p.$2),
                ),
            if (1000 -
                    parts.fold<int>(
                      0,
                      (s, p) =>
                          s +
                          (p.$1 > 0
                              ? math.max(1, (p.$1 / scale * 1000).round())
                              : 0),
                    ) >
                0)
              Expanded(
                flex: math.max(
                  1,
                  1000 -
                      parts.fold<int>(
                        0,
                        (s, p) =>
                            s +
                            (p.$1 > 0
                                ? math.max(1, (p.$1 / scale * 1000).round())
                                : 0),
                      ),
                ),
                child: const ColoredBox(color: Color(0xFFF1F5F9)),
              ),
          ],
        ),
      ),
    );

    Widget label(String l, double v, Key k) => Row(
      children: [
        Text(l, style: const TextStyle(fontWeight: FontWeight.w700)),
        const Spacer(),
        Text(
          '${kcalText(v)} kcal',
          key: k,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ],
    );

    final headline = intakeKcal <= 0
        ? t.tr('食事が未記録です', 'No meals logged')
        : over
        ? t.tr(
            '推定消費より ${kcalText(diff)} kcal 多い',
            '${kcalText(diff)} kcal above expenditure',
          )
        : t.tr(
            '推定消費より ${kcalText(-diff)} kcal 少ない',
            '${kcalText(-diff)} kcal below expenditure',
          );

    return _Card(
      key: const Key('energy_card'),
      title: title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          label(t.tr('摂取', 'Eaten'), intakeKcal, const Key('energy_intake')),
          const SizedBox(height: 4),
          bar([
            (intakeKcal, over ? kFatColor : kIntakeColor),
          ], key: const Key('energy_intake_bar')),
          const SizedBox(height: 12),
          label(t.tr('推定消費', 'Expenditure'), total, const Key('energy_total')),
          const SizedBox(height: 4),
          bar([
            (e.basal, kBasalColor),
            (e.daily, kDailyColor),
            (e.training, kTrainingColor),
          ], key: const Key('energy_total_bar')),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              _legend(
                kBasalColor,
                '${t.tr('基礎代謝', 'Basal')} ${kcalText(e.basal)}',
              ),
              _legend(
                kDailyColor,
                '${t.tr('日常活動', 'Daily')} ${kcalText(e.daily)}',
              ),
              _legend(
                kTrainingColor,
                '${t.tr('トレーニング', 'Training')} ${kcalText(e.training)}',
              ),
            ],
          ),
          const Divider(height: 24),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$pct%',
                key: const Key('energy_pct'),
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  color: over ? kFatColor : kIntakeColor,
                  height: 1.1,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    headline,
                    key: const Key('energy_headline'),
                    style: const TextStyle(
                      color: AppTheme.textMedium,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (isToday) ...[
            const SizedBox(height: 6),
            Text(
              t.tr(
                '今日は1日分の推定消費に対する、ここまでの摂取です。',
                'Today: intake so far against the whole day\'s estimate.',
              ),
              style: const TextStyle(color: AppTheme.textLight, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }
}

/// Trend charts over the last 7 / 14 / 30 days ending on [end].
class MealTrendSection extends StatefulWidget {
  const MealTrendSection({
    super.key,
    required this.end,
    required this.byDay,
    required this.estimator,
    required this.t,
  });
  final DateTime end;
  final Map<DateTime, MacroTotals> byDay;
  final EnergyEstimator estimator;
  final Strings t;

  @override
  State<MealTrendSection> createState() => _MealTrendSectionState();
}

class _MealTrendSectionState extends State<MealTrendSection> {
  int _days = 7;

  Strings get t => widget.t;

  List<DateTime> get _range => [
    for (var i = _days - 1; i >= 0; i--)
      DateTime(widget.end.year, widget.end.month, widget.end.day - i),
  ];

  Widget _bottomTitle(double v, List<DateTime> days) {
    final i = v.round();
    if (i < 0 || i >= days.length || (v - i).abs() > 0.01) {
      return const SizedBox();
    }
    final step = _days <= 7 ? 1 : (_days <= 14 ? 2 : 5);
    if ((days.length - 1 - i) % step != 0) return const SizedBox();
    final d = days[i];
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        '${d.month}/${d.day}',
        style: const TextStyle(fontSize: 10, color: AppTheme.textMedium),
      ),
    );
  }

  FlTitlesData _titles(List<DateTime> days, {String Function(double)? left}) =>
      FlTitlesData(
        topTitles: const AxisTitles(),
        rightTitles: const AxisTitles(),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 38,
            getTitlesWidget: (v, meta) {
              if (v == meta.max || v == meta.min && v != 0) {
                return const SizedBox();
              }
              return Text(
                left?.call(v) ?? kcalText(v),
                style: const TextStyle(
                  fontSize: 10,
                  color: AppTheme.textMedium,
                ),
              );
            },
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 24,
            interval: 1,
            getTitlesWidget: (v, _) => _bottomTitle(v, days),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final days = _range;
    final est = widget.estimator;
    final intake = [for (final d in days) widget.byDay[d]?.kcal ?? 0.0];
    final spend = [for (final d in days) est.on(d)?.total];
    final logged = [
      for (var i = 0; i < days.length; i++)
        if (widget.byDay[days[i]] != null) i,
    ];

    // Averages over the days that actually have meals logged.
    double? avgIntake;
    double? avgSpend;
    if (logged.isNotEmpty) {
      avgIntake =
          logged.fold<double>(0, (s, i) => s + intake[i]) / logged.length;
      final withSpend = logged.where((i) => spend[i] != null).toList();
      if (withSpend.isNotEmpty) {
        avgSpend =
            withSpend.fold<double>(0, (s, i) => s + spend[i]!) /
            withSpend.length;
      }
    }

    final maxKcal = [
      ...intake,
      ...spend.whereType<double>(),
      500.0,
    ].reduce(math.max);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<int>(
            key: const Key('trend_range'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: 7,
                label: Text(t.tr('7日', '7 days'), key: const Key('trend_7')),
              ),
              ButtonSegment(
                value: 14,
                label: Text(t.tr('14日', '14 days'), key: const Key('trend_14')),
              ),
              ButtonSegment(
                value: 30,
                label: Text(t.tr('30日', '30 days'), key: const Key('trend_30')),
              ),
            ],
            selected: {_days},
            onSelectionChanged: (s) => setState(() => _days = s.first),
          ),
        ),
        const SizedBox(height: 12),
        _Card(
          key: const Key('trend_kcal'),
          title: t.tr('カロリーの推移', 'Calories over time'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 190,
                child: BarChart(
                  BarChartData(
                    maxY: maxKcal * 1.15,
                    minY: 0,
                    gridData: FlGridData(
                      drawVerticalLine: false,
                      getDrawingHorizontalLine: (_) => const FlLine(
                        color: Color(0xFFE2E8F0),
                        strokeWidth: 1,
                      ),
                    ),
                    borderData: FlBorderData(show: false),
                    titlesData: _titles(days),
                    barTouchData: BarTouchData(
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) => Colors.white,
                        getTooltipItem: (g, gi, rod, ri) {
                          final d = days[g.x];
                          final name = ri == 0
                              ? t.tr('摂取', 'Eaten')
                              : t.tr('消費', 'Spent');
                          return BarTooltipItem(
                            '${d.month}/${d.day} $name\n${kcalText(rod.toY)} kcal',
                            TextStyle(
                              color: ri == 0 ? kIntakeColor : kBasalColor,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          );
                        },
                      ),
                    ),
                    groupsSpace: 0,
                    barGroups: [
                      for (var i = 0; i < days.length; i++)
                        BarChartGroupData(
                          x: i,
                          barsSpace: 1,
                          barRods: [
                            BarChartRodData(
                              toY: intake[i],
                              width: _days <= 7 ? 12 : (_days <= 14 ? 8 : 4),
                              color: spend[i] != null && intake[i] > spend[i]!
                                  ? kFatColor
                                  : kIntakeColor,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(3),
                              ),
                            ),
                            BarChartRodData(
                              toY: spend[i] ?? 0,
                              width: _days <= 7 ? 12 : (_days <= 14 ? 8 : 4),
                              color: kDailyColor,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(3),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  _legend(kIntakeColor, t.tr('摂取', 'Eaten')),
                  _legend(kFatColor, t.tr('摂取(消費超え)', 'Eaten (over)')),
                  _legend(kDailyColor, t.tr('推定消費', 'Expenditure')),
                ],
              ),
              if (!est.ready) ...[
                const SizedBox(height: 6),
                Text(
                  t.tr(
                    '身体情報を入れると、推定消費の棒が表示されます。',
                    'Enter body data to see the expenditure bars.',
                  ),
                  style: const TextStyle(
                    color: AppTheme.textLight,
                    fontSize: 11,
                  ),
                ),
              ],
              if (avgIntake != null) ...[
                const Divider(height: 20),
                Text(
                  key: const Key('trend_avg'),
                  avgSpend == null
                      ? t.tr(
                          '記録した日の平均摂取 ${kcalText(avgIntake)} kcal',
                          'Average eaten on logged days: ${kcalText(avgIntake)} kcal',
                        )
                      : t.tr(
                          '記録した日の平均  摂取 ${kcalText(avgIntake)} / 消費 ${kcalText(avgSpend)} kcal(差 ${avgIntake - avgSpend >= 0 ? '+' : '-'}${kcalText((avgIntake - avgSpend).abs())})',
                          'Logged-day average  eaten ${kcalText(avgIntake)} / spent ${kcalText(avgSpend)} kcal (diff ${avgIntake - avgSpend >= 0 ? '+' : '-'}${kcalText((avgIntake - avgSpend).abs())})',
                        ),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        _pfcTrend(days),
      ],
    );
  }

  Widget _pfcTrend(List<DateTime> days) {
    final byDay = widget.byDay;
    final logged = [
      for (var i = 0; i < days.length; i++)
        if (byDay[days[i]] != null) i,
    ];
    List<FlSpot> spots(double Function(MacroTotals) f) => [
      for (final i in logged) FlSpot(i.toDouble(), f(byDay[days[i]]!)),
    ];
    LineChartBarData line(List<FlSpot> s, Color c) => LineChartBarData(
      spots: s,
      color: c,
      barWidth: 2.5,
      isCurved: false,
      dotData: FlDotData(show: _days <= 14),
    );
    final all = [
      for (final i in logged) ...[
        byDay[days[i]]!.protein,
        byDay[days[i]]!.fat,
        byDay[days[i]]!.carbs,
      ],
      50.0,
    ];
    final maxY = all.reduce(math.max) * 1.15;

    double? avg(double Function(MacroTotals) f) => logged.isEmpty
        ? null
        : logged.fold<double>(0, (s, i) => s + f(byDay[days[i]]!)) /
              logged.length;
    double r1(double v) => (v * 10).round() / 10;
    final ap = avg((m) => m.protein);
    final af = avg((m) => m.fat);
    final ac = avg((m) => m.carbs);

    return _Card(
      key: const Key('trend_pfc'),
      title: t.tr('PFCの推移(g)', 'PFC over time (g)'),
      child: logged.isEmpty
          ? Text(
              t.tr('この期間の食事記録はまだありません', 'No meals logged in this period'),
              key: const Key('trend_pfc_empty'),
              style: const TextStyle(color: AppTheme.textMedium),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 190,
                  child: LineChart(
                    LineChartData(
                      minX: 0,
                      maxX: (days.length - 1).toDouble(),
                      minY: 0,
                      maxY: maxY,
                      gridData: FlGridData(
                        drawVerticalLine: false,
                        getDrawingHorizontalLine: (_) => const FlLine(
                          color: Color(0xFFE2E8F0),
                          strokeWidth: 1,
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      titlesData: _titles(
                        days,
                        left: (v) => v.round().toString(),
                      ),
                      lineTouchData: LineTouchData(
                        touchTooltipData: LineTouchTooltipData(
                          getTooltipColor: (_) => Colors.white,
                          getTooltipItems: (touched) => [
                            for (final s in touched)
                              LineTooltipItem(
                                '${['P', 'F', 'C'][s.barIndex]} ${formatGrams(s.y)}g',
                                TextStyle(
                                  color: [
                                    kProteinColor,
                                    kFatColor,
                                    kCarbColor,
                                  ][s.barIndex],
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                          ],
                        ),
                      ),
                      lineBarsData: [
                        line(spots((m) => m.protein), kProteinColor),
                        line(spots((m) => m.fat), kFatColor),
                        line(spots((m) => m.carbs), kCarbColor),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    _legend(kProteinColor, 'P', line: true),
                    _legend(kFatColor, 'F', line: true),
                    _legend(kCarbColor, 'C', line: true),
                  ],
                ),
                const Divider(height: 20),
                Text(
                  key: const Key('trend_pfc_avg'),
                  t.tr(
                    '記録した日の平均  P ${formatGrams(r1(ap!))}g / F ${formatGrams(r1(af!))}g / C ${formatGrams(r1(ac!))}g',
                    'Logged-day average  P ${formatGrams(r1(ap))}g / F ${formatGrams(r1(af))}g / C ${formatGrams(r1(ac))}g',
                  ),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
    );
  }
}
