import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../data/energy.dart';
import '../data/meal_advice.dart';
import '../data/models/meal.dart';
import '../data/models/plan.dart';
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

/// Ring of the day's energy split (P / F / C) with the kcal in the middle.
class MacroDonutChart extends StatelessWidget {
  const MacroDonutChart({
    super.key,
    required this.total,
    this.size = 120,
    this.ring = 18,
    this.hole = 38,
    this.kcalSize = 18,
  });
  final MacroTotals total;
  final double size;
  final double ring;
  final double hole;
  final double kcalSize;

  @override
  Widget build(BuildContext context) {
    final share = total.energyShare;
    final empty = total.kcal <= 0;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          PieChart(
            PieChartData(
              sectionsSpace: empty ? 0 : 2,
              centerSpaceRadius: hole,
              startDegreeOffset: -90,
              sections: empty
                  ? [
                      PieChartSectionData(
                        value: 1,
                        color: AppTheme.border,
                        radius: ring,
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
                            radius: ring,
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
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: kcalSize,
                ),
              ),
              const Text(
                'kcal',
                style: TextStyle(color: AppTheme.textMedium, fontSize: 10),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Donut of where the day's energy came from (protein / fat / carbs).
class MacroDonutCard extends StatelessWidget {
  const MacroDonutCard({
    super.key,
    required this.total,
    required this.t,
    this.goal,
  });
  final MacroTotals total;
  final Strings t;

  /// The user's daily target. Without one, [kReferenceShare] is the yardstick.
  final NutritionGoal? goal;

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

    final g = goal;
    final hasGoal = g != null && g.kcal > 0;
    final ideal = hasGoal ? g.energyShare : kReferenceShare;
    return _Card(
      key: const Key('macro_donut'),
      title: t.tr('PFCバランス(エネルギー比)', 'PFC balance (share of energy)'),
      child: Column(
        children: [
          Row(
            children: [
              MacroDonutChart(total: total),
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
                    row(
                      'f',
                      'F',
                      t.tr('脂質', 'Fat'),
                      total.fat,
                      share.f,
                      kFatColor,
                    ),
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
          if (!empty) ...[
            const Divider(height: 24),
            _DeviationSection(
              share: share,
              ideal: ideal,
              hasGoal: hasGoal,
              t: t,
            ),
          ],
        ],
      ),
    );
  }
}

/// Standard energy split used when no goal is set. Muscle-building oriented:
/// protein at the top of the Japanese dietary reference range (13-20 %),
/// fat 20-30 %, carbs 50-65 %.
const ({double p, double f, double c}) kReferenceShare = (
  p: 0.20,
  f: 0.25,
  c: 0.55,
);

/// Within this many percentage points counts as "on target".
const double kOnTargetPts = 3;

/// "ほぼ理想" / "+26 pt" for one macro (actual vs ideal share, both 0..1).
({String label, Color color, bool ok}) pfcGap(
  double actual,
  double want,
  Strings t,
) {
  final diff = (actual - want) * 100;
  final ok = diff.abs() < kOnTargetPts;
  final r = diff.round();
  return (
    label: ok ? t.tr('ほぼ理想', 'On target') : '${r > 0 ? '+' : ''}$r pt',
    color: ok ? AppTheme.successGreen : AppTheme.warningAmber,
    ok: ok,
  );
}

/// Amber / green notes about what to eat next (see [mealAdvice]).
class MealAdviceBox extends StatelessWidget {
  const MealAdviceBox({super.key, required this.items});
  final List<MealAdvice> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const Key('meal_advice'),
      children: [
        for (var i = 0; i < items.length; i++)
          Container(
            key: Key('advice_${items[i].kind.name}'),
            width: double.infinity,
            margin: EdgeInsets.only(top: i == 0 ? 0 : 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color:
                  (items[i].warn
                          ? AppTheme.warningAmber
                          : (items[i].kind == AdviceKind.good
                                ? AppTheme.successGreen
                                : AppTheme.primary))
                      .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  items[i].warn
                      ? Icons.restaurant_menu
                      : (items[i].kind == AdviceKind.good
                            ? Icons.check_circle_outline
                            : Icons.info_outline),
                  size: 18,
                  color: items[i].warn
                      ? AppTheme.warningAmber
                      : (items[i].kind == AdviceKind.good
                            ? AppTheme.successGreen
                            : AppTheme.primary),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    items[i].text,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textDark,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Actual vs ideal energy share for P / F / C: a bar with a tick at the ideal
/// and the difference in percentage points.
class _DeviationSection extends StatelessWidget {
  const _DeviationSection({
    required this.share,
    required this.ideal,
    required this.hasGoal,
    required this.t,
  });
  final ({double p, double f, double c}) share;
  final ({double p, double f, double c}) ideal;
  final bool hasGoal;
  final Strings t;

  @override
  Widget build(BuildContext context) {
    Widget row(String k, String letter, double actual, double want, Color c) {
      final gap = pfcGap(actual, want, t);
      final label = gap.label;
      final color = gap.color;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  letter,
                  style: TextStyle(color: c, fontWeight: FontWeight.w800),
                ),
                const SizedBox(width: 8),
                Text(
                  t.tr(
                    '実際 ${(actual * 100).round()}% / 理想 ${(want * 100).round()}%',
                    'Actual ${(actual * 100).round()}% / ideal ${(want * 100).round()}%',
                  ),
                  style: const TextStyle(fontSize: 12),
                ),
                const Spacer(),
                Text(
                  label,
                  key: Key('dev_$k'),
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            LayoutBuilder(
              builder: (context, box) {
                final w = box.maxWidth;
                double x(double v) => (v.clamp(0.0, 1.0)) * w;
                return SizedBox(
                  height: 10,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: const ColoredBox(color: Color(0xFFF1F5F9)),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        top: 1,
                        bottom: 1,
                        width: x(actual),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: ColoredBox(color: c),
                        ),
                      ),
                      Positioned(
                        left: x(want) - 1,
                        top: -2,
                        bottom: -2,
                        width: 2,
                        child: const ColoredBox(color: AppTheme.textDark),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      );
    }

    return Column(
      key: const Key('macro_deviation'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t.tr('理想とのずれ', 'Gap from the ideal'),
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
        const SizedBox(height: 2),
        Text(
          hasGoal
              ? t.tr(
                  '理想=プランで設定した目標のPFC比(黒い線)',
                  'Ideal = the P/F/C split of your goal (black tick)',
                )
              : t.tr(
                  '理想=筋トレ向けの標準 P20 / F25 / C55%(黒い線)。プランで目標を設定すると、それが基準になります',
                  'Ideal = muscle-building standard P20 / F25 / C55% (black tick). Set a goal in Plan to use yours',
                ),
          key: const Key('dev_basis'),
          style: const TextStyle(color: AppTheme.textMedium, fontSize: 11),
        ),
        const SizedBox(height: 6),
        row('p', 'P', share.p, ideal.p, kProteinColor),
        row('f', 'F', share.f, ideal.f, kFatColor),
        row('c', 'C', share.c, ideal.c, kCarbColor),
      ],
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
          const SizedBox(height: 6),
          Row(
            key: const Key('energy_training_link'),
            children: [
              const Icon(
                Icons.fitness_center,
                size: 14,
                color: AppTheme.textMedium,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  e.sessionCount == 0
                      ? t.tr(
                          'この日のトレーニング記録: なし(トレーニング分は0 kcal)',
                          'Workouts logged this day: none (training = 0 kcal)',
                        )
                      : t.tr(
                          'この日のトレーニング記録 ${e.sessionCount}回・${e.trainingMinutes}分から計算'
                              '${e.live ? '(実施中・経過時間で加算)' : ''}',
                          'From ${e.sessionCount} logged workout(s), ${e.trainingMinutes} min'
                              '${e.live ? ' (in progress, elapsed so far)' : ''}',
                        ),
                  style: const TextStyle(
                    color: AppTheme.textMedium,
                    fontSize: 12,
                  ),
                ),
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

/// Ranges offered by the trend selector. d* are per day, y1 is the average of
/// each of the last 12 months, y10 the average of each of the last 10 years.
enum TrendRange { d7, d14, d30, y1, y10 }

/// One bar / point of the trend chart: a day, or a month / year average over
/// the days that have meals logged.
class TrendBucket {
  const TrendBucket({
    required this.date,
    required this.intake,
    required this.spend,
    required this.macros,
    required this.logged,
  });

  /// The day, the first of the month, or Jan 1 of the year.
  final DateTime date;

  /// Eaten kcal (average per logged day for month / year buckets); 0 if none.
  final double intake;

  /// Estimated expenditure kcal, or null when it cannot be estimated.
  final double? spend;

  /// P / F / C in grams (average per logged day), null with no meals.
  final MacroTotals? macros;

  /// Number of days with meals logged in this bucket.
  final int logged;
}

class TrendData {
  const TrendData({
    required this.buckets,
    required this.loggedDays,
    this.avgIntake,
    this.avgSpend,
    this.avgMacros,
  });
  final List<TrendBucket> buckets;
  final int loggedDays;
  final double? avgIntake;
  final double? avgSpend;
  final MacroTotals? avgMacros;
}

/// Builds the buckets for [range] ending on [end]. Month / year buckets average
/// over the days that have meals logged (expenditure over the same days).
TrendData buildTrend({
  required DateTime end,
  required TrendRange range,
  required Map<DateTime, MacroTotals> byDay,
  required EnergyEstimator estimator,
}) {
  final e = DateTime(end.year, end.month, end.day);
  final buckets = <TrendBucket>[];
  DateTime windowStart;

  switch (range) {
    case TrendRange.d7:
    case TrendRange.d14:
    case TrendRange.d30:
      final n = range == TrendRange.d7
          ? 7
          : (range == TrendRange.d14 ? 14 : 30);
      for (var i = n - 1; i >= 0; i--) {
        final day = DateTime(e.year, e.month, e.day - i);
        final m = byDay[day];
        buckets.add(
          TrendBucket(
            date: day,
            intake: m?.kcal ?? 0,
            spend: estimator.on(day)?.total,
            macros: m,
            logged: m == null ? 0 : 1,
          ),
        );
      }
      windowStart = buckets.first.date;
    case TrendRange.y1:
    case TrendRange.y10:
      final monthly = range == TrendRange.y1;
      final n = monthly ? 12 : 10;
      final slots = [
        for (var i = n - 1; i >= 0; i--)
          monthly
              ? DateTime(e.year, e.month - i, 1)
              : DateTime(e.year - i, 1, 1),
      ];
      windowStart = slots.first;
      DateTime keyOf(DateTime d) =>
          monthly ? DateTime(d.year, d.month, 1) : DateTime(d.year, 1, 1);
      final sums = {
        for (final s in slots) s: <double>[0, 0, 0, 0, 0, 0],
      };
      // [p, f, c, days, spendSum, spendDays]
      for (final en in byDay.entries) {
        if (en.key.isBefore(windowStart) || en.key.isAfter(e)) continue;
        final acc = sums[keyOf(en.key)];
        if (acc == null) continue;
        acc[0] += en.value.protein;
        acc[1] += en.value.fat;
        acc[2] += en.value.carbs;
        acc[3] += 1;
        final sp = estimator.on(en.key)?.total;
        if (sp != null) {
          acc[4] += sp;
          acc[5] += 1;
        }
      }
      for (final s in slots) {
        final a = sums[s]!;
        final days = a[3];
        final macros = days == 0
            ? null
            : MacroTotals(a[0] / days, a[1] / days, a[2] / days);
        buckets.add(
          TrendBucket(
            date: s,
            intake: macros?.kcal ?? 0,
            spend: a[5] == 0 ? null : a[4] / a[5],
            macros: macros,
            logged: days.round(),
          ),
        );
      }
  }

  // Overall averages over every logged day in the window.
  var p = 0.0, f = 0.0, c = 0.0, spendSum = 0.0;
  var days = 0, spendDays = 0;
  for (final en in byDay.entries) {
    if (en.key.isBefore(windowStart) || en.key.isAfter(e)) continue;
    p += en.value.protein;
    f += en.value.fat;
    c += en.value.carbs;
    days++;
    final sp = estimator.on(en.key)?.total;
    if (sp != null) {
      spendSum += sp;
      spendDays++;
    }
  }
  if (days == 0) return TrendData(buckets: buckets, loggedDays: 0);
  final avg = MacroTotals(p / days, f / days, c / days);
  return TrendData(
    buckets: buckets,
    loggedDays: days,
    avgIntake: avg.kcal,
    avgSpend: spendDays == 0 ? null : spendSum / spendDays,
    avgMacros: avg,
  );
}

/// A tick step so that four steps cover [max].
double _niceStep(double max, {int intervals = 4}) {
  if (max <= 0) return 1;
  final raw = max / intervals;
  final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  for (final m in const [1.0, 2.0, 2.5, 5.0, 10.0]) {
    if (m * mag >= raw - 1e-9) return m * mag;
  }
  return 10 * mag;
}

/// One chart for calories (bars, left axis, kcal) and P / F / C (lines, right
/// axis, grams). fl_chart cannot mix bars and lines in one widget, so a bar
/// chart and a line chart with identical plot areas are stacked; both axes use
/// four steps so their grid lines coincide.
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
  TrendRange _range = TrendRange.d7;

  static const double _leftW = 40;
  static const double _rightW = 34;
  static const double _bottomH = 24;
  static const double _chartH = 220;

  Strings get t => widget.t;

  String _bucketLabel(TrendBucket b) => switch (_range) {
    TrendRange.y1 => t.tr('${b.date.month}月', '${b.date.month}'),
    TrendRange.y10 => '${b.date.year}',
    _ => '${b.date.month}/${b.date.day}',
  };

  String _tooltipTitle(TrendBucket b) => switch (_range) {
    TrendRange.y1 => t.tr(
      '${b.date.year}年${b.date.month}月の平均',
      '${b.date.year}-${b.date.month.toString().padLeft(2, '0')} average',
    ),
    TrendRange.y10 => t.tr('${b.date.year}年の平均', '${b.date.year} average'),
    _ => '${b.date.month}/${b.date.day}',
  };

  int get _labelStep => switch (_range) {
    TrendRange.d7 => 1,
    TrendRange.d14 => 2,
    TrendRange.d30 => 5,
    _ => 1,
  };

  double get _rodWidth => switch (_range) {
    TrendRange.d7 => 12,
    TrendRange.d14 => 8,
    TrendRange.d30 => 4,
    TrendRange.y1 => 9,
    TrendRange.y10 => 12,
  };

  Widget _bottomTitle(double v, List<TrendBucket> bs) {
    final i = v.round();
    if (i < 0 || i >= bs.length || (v - i).abs() > 0.01) {
      return const SizedBox();
    }
    if ((bs.length - 1 - i) % _labelStep != 0) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        _bucketLabel(bs[i]),
        style: const TextStyle(fontSize: 10, color: AppTheme.textMedium),
      ),
    );
  }

  Widget _tick(String s, {TextAlign align = TextAlign.right}) => Text(
    s,
    textAlign: align,
    style: const TextStyle(fontSize: 10, color: AppTheme.textMedium),
  );

  @override
  Widget build(BuildContext context) {
    final data = buildTrend(
      end: widget.end,
      range: _range,
      byDay: widget.byDay,
      estimator: widget.estimator,
    );
    final bs = data.buckets;
    final n = bs.length;
    final est = widget.estimator;

    final maxKcal = [
      for (final b in bs) ...[b.intake, b.spend ?? 0],
      500.0,
    ].reduce(math.max);
    final maxG = [
      for (final b in bs)
        if (b.macros != null) ...[
          b.macros!.protein,
          b.macros!.fat,
          b.macros!.carbs,
        ],
      40.0,
    ].reduce(math.max);
    final kStep = _niceStep(maxKcal * 1.03);
    final gStep = _niceStep(maxG * 1.03);
    final kTop = kStep * 4;
    final gTop = gStep * 4;

    List<FlSpot> spots(double Function(MacroTotals) f) => [
      for (var i = 0; i < n; i++)
        if (bs[i].macros != null) FlSpot(i.toDouble(), f(bs[i].macros!)),
    ];
    LineChartBarData line(List<FlSpot> s, Color c) => LineChartBarData(
      spots: s,
      color: c,
      barWidth: 2.5,
      isCurved: false,
      dotData: FlDotData(show: n <= 14),
    );

    final grid = FlGridData(
      drawVerticalLine: false,
      horizontalInterval: kStep,
      getDrawingHorizontalLine: (_) =>
          const FlLine(color: Color(0xFFE2E8F0), strokeWidth: 1),
    );
    const noTitle = AxisTitles();
    SideTitles blank(double reserved, {double? interval}) => SideTitles(
      showTitles: true,
      reservedSize: reserved,
      interval: interval,
      getTitlesWidget: (_, _) => const SizedBox(),
    );

    final bar = BarChart(
      BarChartData(
        maxY: kTop,
        minY: 0,
        gridData: grid,
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: noTitle,
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: _leftW,
              interval: kStep,
              getTitlesWidget: (v, _) => _tick(kcalText(v)),
            ),
          ),
          rightTitles: AxisTitles(sideTitles: blank(_rightW, interval: kStep)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: _bottomH,
              interval: 1,
              getTitlesWidget: (v, _) => _bottomTitle(v, bs),
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchExtraThreshold: const EdgeInsets.symmetric(
            horizontal: 4,
            vertical: 400,
          ),
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => Colors.white,
            fitInsideHorizontally: true,
            getTooltipItem: (g, gi, rod, ri) {
              final b = bs[g.x];
              if (b.logged == 0 && b.spend == null) return null;
              const gray = TextStyle(
                color: AppTheme.textMedium,
                fontWeight: FontWeight.w600,
                fontSize: 11,
              );
              final m = b.macros;
              return BarTooltipItem(
                _tooltipTitle(b),
                const TextStyle(
                  color: AppTheme.textDark,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
                children: [
                  TextSpan(
                    text: b.logged == 0
                        ? '\n${t.tr('食事の記録なし', 'No meals logged')}'
                        : '\n${t.tr('摂取', 'Eaten')} ${kcalText(b.intake)} kcal',
                    style: gray,
                  ),
                  if (b.spend != null)
                    TextSpan(
                      text:
                          '\n${t.tr('消費', 'Spent')} ${kcalText(b.spend!)} kcal',
                      style: gray,
                    ),
                  if (m != null) ...[
                    TextSpan(
                      text: '\nP ${formatGrams(_r1(m.protein))}g',
                      style: gray.copyWith(color: kProteinColor),
                    ),
                    TextSpan(
                      text: '  F ${formatGrams(_r1(m.fat))}g',
                      style: gray.copyWith(color: kFatColor),
                    ),
                    TextSpan(
                      text: '  C ${formatGrams(_r1(m.carbs))}g',
                      style: gray.copyWith(color: kCarbColor),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
        barGroups: [
          for (var i = 0; i < n; i++)
            BarChartGroupData(
              x: i,
              barsSpace: 1,
              barRods: [
                BarChartRodData(
                  toY: bs[i].intake,
                  width: _rodWidth,
                  color: bs[i].spend != null && bs[i].intake > bs[i].spend!
                      ? kFatColor
                      : kIntakeColor,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(3),
                  ),
                ),
                BarChartRodData(
                  toY: bs[i].spend ?? 0,
                  width: _rodWidth,
                  color: kDailyColor,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(3),
                  ),
                ),
              ],
            ),
        ],
      ),
    );

    final lines = data.loggedDays == 0
        ? null
        : LineChart(
            LineChartData(
              minX: -0.5,
              maxX: n - 0.5,
              minY: 0,
              maxY: gTop,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              lineTouchData: const LineTouchData(enabled: false),
              titlesData: FlTitlesData(
                topTitles: noTitle,
                leftTitles: AxisTitles(
                  sideTitles: blank(_leftW, interval: gStep),
                ),
                rightTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: _rightW,
                    interval: gStep,
                    getTitlesWidget: (v, _) =>
                        _tick(v.round().toString(), align: TextAlign.left),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: blank(_bottomH, interval: 1),
                ),
              ),
              lineBarsData: [
                line(spots((m) => m.protein), kProteinColor),
                line(spots((m) => m.fat), kFatColor),
                line(spots((m) => m.carbs), kCarbColor),
              ],
            ),
          );

    final captionStyle = const TextStyle(
      fontSize: 10,
      color: AppTheme.textLight,
      fontWeight: FontWeight.w700,
    );
    final avg = data.avgMacros;
    final aIntake = data.avgIntake;
    final aSpend = data.avgSpend;
    final note = switch (_range) {
      TrendRange.y1 => t.tr(
        '各月の平均(食事を記録した日の1日あたり)',
        'Monthly average per logged day',
      ),
      TrendRange.y10 => t.tr(
        '各年の平均(食事を記録した日の1日あたり)',
        'Yearly average per logged day',
      ),
      _ => null,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<TrendRange>(
            key: const Key('trend_range'),
            showSelectedIcon: false,
            style: const ButtonStyle(
              padding: WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 4),
              ),
              visualDensity: VisualDensity.compact,
            ),
            segments: [
              ButtonSegment(
                value: TrendRange.d7,
                label: Text(t.tr('7日', '7d'), key: const Key('trend_7')),
              ),
              ButtonSegment(
                value: TrendRange.d14,
                label: Text(t.tr('14日', '14d'), key: const Key('trend_14')),
              ),
              ButtonSegment(
                value: TrendRange.d30,
                label: Text(t.tr('30日', '30d'), key: const Key('trend_30')),
              ),
              ButtonSegment(
                value: TrendRange.y1,
                label: Text(t.tr('1年', '1y'), key: const Key('trend_1y')),
              ),
              ButtonSegment(
                value: TrendRange.y10,
                label: Text(t.tr('10年', '10y'), key: const Key('trend_10y')),
              ),
            ],
            selected: {_range},
            onSelectionChanged: (s) => setState(() => _range = s.first),
          ),
        ),
        const SizedBox(height: 12),
        _Card(
          key: const Key('trend_chart'),
          title: t.tr('カロリーとPFCの推移', 'Calories and PFC over time'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (note != null) ...[
                Text(
                  note,
                  key: const Key('trend_note'),
                  style: const TextStyle(
                    color: AppTheme.textMedium,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('kcal', style: captionStyle),
                  Text(t.tr('g (PFC)', 'g (PFC)'), style: captionStyle),
                ],
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: _chartH,
                child: Stack(
                  children: [
                    Positioned.fill(child: bar),
                    if (lines != null)
                      Positioned.fill(child: IgnorePointer(child: lines)),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  _legend(kIntakeColor, t.tr('摂取kcal', 'Eaten kcal')),
                  _legend(kFatColor, t.tr('摂取(消費超え)', 'Eaten (over)')),
                  _legend(kDailyColor, t.tr('推定消費kcal', 'Expenditure kcal')),
                  _legend(kProteinColor, 'P', line: true),
                  _legend(kFatColor, 'F', line: true),
                  _legend(kCarbColor, 'C', line: true),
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
              if (data.loggedDays == 0) ...[
                const SizedBox(height: 6),
                Text(
                  t.tr('この期間の食事記録はまだありません', 'No meals logged in this period'),
                  key: const Key('trend_empty'),
                  style: const TextStyle(color: AppTheme.textMedium),
                ),
              ] else ...[
                const Divider(height: 20),
                Text(
                  key: const Key('trend_avg'),
                  aSpend == null
                      ? t.tr(
                          '記録した日の平均摂取 ${kcalText(aIntake!)} kcal',
                          'Average eaten on logged days: ${kcalText(aIntake)} kcal',
                        )
                      : t.tr(
                          '記録した日の平均  摂取 ${kcalText(aIntake!)} / 消費 ${kcalText(aSpend)} kcal(差 ${aIntake - aSpend >= 0 ? '+' : '-'}${kcalText((aIntake - aSpend).abs())})',
                          'Logged-day average  eaten ${kcalText(aIntake)} / spent ${kcalText(aSpend)} kcal (diff ${aIntake - aSpend >= 0 ? '+' : '-'}${kcalText((aIntake - aSpend).abs())})',
                        ),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  key: const Key('trend_pfc_avg'),
                  'P ${formatGrams(_r1(avg!.protein))}g / F ${formatGrams(_r1(avg.fat))}g / C ${formatGrams(_r1(avg.carbs))}g',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

double _r1(double v) => (v * 10).round() / 10;

/// Small 7-day calorie bars (eaten vs estimated expenditure) for the home
/// screen. No axes: the day letters and the legend carry the meaning.
class MiniKcalChart extends StatelessWidget {
  const MiniKcalChart({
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
  Widget build(BuildContext context) {
    final data = buildTrend(
      end: end,
      range: TrendRange.d7,
      byDay: byDay,
      estimator: estimator,
    );
    final bs = data.buckets;
    final top =
        [
          for (final b in bs) ...[b.intake, b.spend ?? 0],
          500.0,
        ].reduce(math.max) *
        1.1;
    const wd = ['月', '火', '水', '木', '金', '土', '日'];
    const wdEn = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 96,
          child: BarChart(
            BarChartData(
              maxY: top,
              minY: 0,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              barTouchData: BarTouchData(enabled: false),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(),
                leftTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 20,
                    getTitlesWidget: (v, _) {
                      final i = v.round();
                      if (i < 0 || i >= bs.length) return const SizedBox();
                      final w = bs[i].date.weekday - 1;
                      final isToday = i == bs.length - 1;
                      return Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          t.tr(wd[w], wdEn[w]),
                          style: TextStyle(
                            fontSize: 10,
                            color: isToday
                                ? AppTheme.primary
                                : AppTheme.textMedium,
                            fontWeight: isToday
                                ? FontWeight.w800
                                : FontWeight.w400,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              barGroups: [
                for (var i = 0; i < bs.length; i++)
                  BarChartGroupData(
                    x: i,
                    barsSpace: 2,
                    barRods: [
                      BarChartRodData(
                        toY: bs[i].intake,
                        width: 11,
                        color:
                            bs[i].spend != null && bs[i].intake > bs[i].spend!
                            ? kFatColor
                            : kIntakeColor,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(3),
                        ),
                      ),
                      BarChartRodData(
                        toY: bs[i].spend ?? 0,
                        width: 11,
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
        const SizedBox(height: 6),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            _legend(kIntakeColor, t.tr('摂取', 'Eaten')),
            if (estimator.ready) _legend(kDailyColor, t.tr('推定消費', 'Spent')),
          ],
        ),
      ],
    );
  }
}
