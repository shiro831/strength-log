import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../data/app_database.dart';
import '../data/steps_stats.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';
import 'meal_charts.dart' show TrendRange, niceStep;
import 'steps_card.dart';

/// Full steps page: goal and streak, a bar chart over 7d / 14d / 30d / 1y /
/// 10y with the goal as a dashed line, and every entered day to edit.
class StepsScreen extends StatefulWidget {
  const StepsScreen({super.key, required this.db, this.now});
  final AppDatabase db;
  final DateTime? now;

  @override
  State<StepsScreen> createState() => _StepsScreenState();
}

class _StepsScreenState extends State<StepsScreen> {
  TrendRange _range = TrendRange.d7;
  bool _showAll = false;

  static const double _leftW = 40;
  static const double _bottomH = 24;
  static const double _chartH = 220;
  static const int _listLimit = 30;

  AppDatabase get db => widget.db;
  DateTime get _today {
    final n = widget.now ?? DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  String _bucketLabel(Strings t, StepsBucket b) => switch (_range) {
    TrendRange.y1 => t.tr('${b.date.month}月', '${b.date.month}'),
    TrendRange.y10 => '${b.date.year}',
    _ => '${b.date.month}/${b.date.day}',
  };

  String _tooltipTitle(Strings t, StepsBucket b) => switch (_range) {
    TrendRange.y1 => t.tr(
      '${b.date.year}年${b.date.month}月の平均',
      '${b.date.year}-${b.date.month.toString().padLeft(2, '0')} average',
    ),
    TrendRange.y10 => t.tr('${b.date.year}年の平均', '${b.date.year} average'),
    _ => '${b.date.month}/${b.date.day}',
  };

  int get _labelStep => switch (_range) {
    TrendRange.d14 => 2,
    TrendRange.d30 => 5,
    _ => 1,
  };

  double get _rodWidth => switch (_range) {
    TrendRange.d7 => 16,
    TrendRange.d14 => 10,
    TrendRange.d30 => 5,
    TrendRange.y1 => 11,
    TrendRange.y10 => 16,
  };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: db,
      builder: (context, _) {
        final t = Strings(db.settings.isJa);
        return Scaffold(
          appBar: AppBar(title: Text(t.tr('歩数', 'Steps'))),
          floatingActionButton: FloatingActionButton.extended(
            key: const Key('steps_fab'),
            icon: const Icon(Icons.add),
            label: Text(t.tr('歩数を記録', 'Log steps')),
            onPressed: () => showStepsDialog(
              context,
              db,
              t,
              today: _today,
              day: defaultStepsDay(db.allSteps(), _today),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              _goalCard(context, t),
              const SizedBox(height: 14),
              _rangeSelector(t),
              const SizedBox(height: 12),
              _chartCard(t),
              const SizedBox(height: 14),
              _entriesCard(context, t),
            ],
          ),
        );
      },
    );
  }

  Widget _goalCard(BuildContext context, Strings t) {
    final goal = db.stepsGoal;
    final all = db.allSteps();
    final streak = goal == null ? 0 : stepsStreak(all, goal, _today);
    final best = goal == null ? 0 : bestStepsStreak(all, goal, _today);
    return Container(
      key: const Key('steps_goal_card'),
      decoration: AppTheme.cardDecoration(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.flag, size: 20, color: AppTheme.primary),
              const SizedBox(width: 8),
              Text(
                goal == null
                    ? t.tr('目標歩数 未設定', 'No step goal yet')
                    : t.tr(
                        '目標 ${formatSteps(goal)}歩 / 日',
                        'Goal ${formatSteps(goal)} steps / day',
                      ),
                key: const Key('steps_goal_title'),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              const Spacer(),
              TextButton(
                key: const Key('steps_goal_edit'),
                onPressed: () => showStepsGoalDialog(context, db, t),
                child: Text(
                  goal == null ? t.tr('設定', 'Set') : t.tr('変更', 'Change'),
                ),
              ),
            ],
          ),
          if (goal != null) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Icon(
                  Icons.local_fire_department,
                  size: 30,
                  color: streak > 0
                      ? AppTheme.warningAmber
                      : AppTheme.textLight,
                ),
                const SizedBox(width: 4),
                Text(
                  '$streak',
                  key: const Key('steps_screen_streak'),
                  style: TextStyle(
                    fontSize: 34,
                    height: 1.0,
                    fontWeight: FontWeight.w800,
                    color: streak > 0
                        ? AppTheme.warningAmber
                        : AppTheme.textMedium,
                  ),
                ),
                const SizedBox(width: 4),
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    t.tr('日連続', 'day streak'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textMedium,
                    ),
                  ),
                ),
                const Spacer(),
                if (best > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      t.tr('最長 $best日', 'Best $best'),
                      key: const Key('steps_best'),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textMedium,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              t.tr(
                '昨日までの連続です。今日の歩数は一日が終わるまで数えません。',
                "Counted up to yesterday; today isn't counted until it's over.",
              ),
              style: const TextStyle(fontSize: 11, color: AppTheme.textMedium),
            ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                t.tr(
                  '目標を決めると、昨日までの連続達成日数が表示されます。',
                  'Set a goal to see how many days in a row you reached it.',
                ),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textMedium,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _rangeSelector(Strings t) => SizedBox(
    width: double.infinity,
    child: SegmentedButton<TrendRange>(
      key: const Key('steps_range'),
      showSelectedIcon: false,
      style: const ButtonStyle(
        padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 4)),
        visualDensity: VisualDensity.compact,
      ),
      segments: [
        ButtonSegment(value: TrendRange.d7, label: Text(t.tr('7日', '7d'))),
        ButtonSegment(value: TrendRange.d14, label: Text(t.tr('14日', '14d'))),
        ButtonSegment(value: TrendRange.d30, label: Text(t.tr('30日', '30d'))),
        ButtonSegment(
          value: TrendRange.y1,
          label: Text(t.tr('1年', '1y'), key: const Key('steps_range_1y')),
        ),
        ButtonSegment(value: TrendRange.y10, label: Text(t.tr('10年', '10y'))),
      ],
      selected: {_range},
      onSelectionChanged: (s) => setState(() => _range = s.first),
    ),
  );

  Widget _chartCard(Strings t) {
    final goal = db.stepsGoal;
    final data = buildStepsTrend(
      end: _today,
      range: _range,
      steps: db.allSteps(),
      goal: goal,
    );
    final bs = data.buckets;
    final n = bs.length;
    final maxV = [
      for (final b in bs) b.value ?? 0,
      if (goal != null) goal.toDouble(),
      4000.0,
    ].reduce((a, b) => a > b ? a : b);
    final step = niceStep(maxV * 1.05);
    final top = step * 4;

    const tickStyle = TextStyle(fontSize: 10, color: AppTheme.textMedium);
    final chart = BarChart(
      BarChartData(
        maxY: top,
        minY: 0,
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: step,
          getDrawingHorizontalLine: (_) =>
              const FlLine(color: Color(0xFFE2E8F0), strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        extraLinesData: ExtraLinesData(
          horizontalLines: [
            if (goal != null && goal <= top)
              HorizontalLine(
                y: goal.toDouble(),
                color: AppTheme.successGreen,
                strokeWidth: 1.5,
                dashArray: [6, 4],
              ),
          ],
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: _leftW,
              interval: step,
              getTitlesWidget: (v, _) => Text(
                compactSteps(v),
                textAlign: TextAlign.right,
                style: tickStyle,
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: _bottomH,
              interval: 1,
              getTitlesWidget: (v, _) {
                final i = v.round();
                if (i < 0 || i >= n || (v - i).abs() > 0.01) {
                  return const SizedBox();
                }
                if ((n - 1 - i) % _labelStep != 0) return const SizedBox();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(_bucketLabel(t, bs[i]), style: tickStyle),
                );
              },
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
              if (b.value == null) return null;
              return BarTooltipItem(
                _tooltipTitle(t, b),
                const TextStyle(
                  color: AppTheme.textDark,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
                children: [
                  TextSpan(
                    text: '\n${formatSteps(b.value!.round())}${t.tr('歩', '')}',
                    style: const TextStyle(
                      color: AppTheme.textMedium,
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        barGroups: [
          for (var i = 0; i < n; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: bs[i].value ?? 0,
                  width: _rodWidth,
                  color: goal != null && (bs[i].value ?? 0) >= goal
                      ? AppTheme.successGreen
                      : AppTheme.primaryLight,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(3),
                  ),
                ),
              ],
            ),
        ],
      ),
    );

    final monthly = _range == TrendRange.y1 || _range == TrendRange.y10;
    final avg = data.average;
    return Container(
      key: const Key('steps_chart_card'),
      decoration: AppTheme.cardDecoration(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t.tr('歩数の推移', 'Steps over time'),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          if (monthly) ...[
            const SizedBox(height: 4),
            Text(
              _range == TrendRange.y1
                  ? t.tr('各月の平均(記録した日の1日あたり)', 'Monthly average per logged day')
                  : t.tr('各年の平均(記録した日の1日あたり)', 'Yearly average per logged day'),
              key: const Key('steps_range_note'),
              style: const TextStyle(fontSize: 11, color: AppTheme.textMedium),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(height: _chartH, child: chart),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              _legend(AppTheme.primaryLight, t.tr('歩数', 'Steps')),
              if (goal != null) ...[
                _legend(AppTheme.successGreen, t.tr('目標達成', 'Goal reached')),
                _legend(
                  AppTheme.successGreen,
                  t.tr('目標ライン', 'Goal line'),
                  line: true,
                ),
              ],
            ],
          ),
          const Divider(height: 20),
          if (avg == null)
            Text(
              t.tr('この期間の歩数記録はまだありません', 'No steps entered in this period'),
              key: const Key('steps_empty'),
              style: const TextStyle(color: AppTheme.textMedium),
            )
          else ...[
            Text(
              t.tr(
                '記録した日の平均 ${formatSteps(avg.round())}歩(${data.enteredDays}日)',
                'Average on logged days: ${formatSteps(avg.round())} (${data.enteredDays} days)',
              ),
              key: const Key('steps_range_avg'),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            if (goal != null) ...[
              const SizedBox(height: 4),
              Text(
                t.tr(
                  '目標達成 ${data.goalDays} / ${data.enteredDays}日',
                  'Goal reached ${data.goalDays} / ${data.enteredDays} days',
                ),
                key: const Key('steps_range_goal'),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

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

  Widget _entriesCard(BuildContext context, Strings t) {
    final all = db.allSteps();
    final goal = db.stepsGoal;
    final days = all.keys.toList()..sort((a, b) => b.compareTo(a));
    final shown = _showAll ? days : days.take(_listLimit).toList();
    return Container(
      key: const Key('steps_entries'),
      decoration: AppTheme.cardDecoration(),
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              t.tr('記録した日(タップで修正)', 'Logged days (tap to edit)'),
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
          ),
          if (days.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                t.tr(
                  'まだ記録がありません。右下のボタンから日付を選んで入力できます。',
                  'Nothing yet. Use the button below to pick a day and enter it.',
                ),
                style: const TextStyle(color: AppTheme.textMedium),
              ),
            ),
          for (final d in shown)
            InkWell(
              key: Key('steps_row_${d.year}-${d.month}-${d.day}'),
              onTap: () =>
                  showStepsDialog(context, db, t, today: _today, day: d),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        t.ja
                            ? '${d.year}年${d.month}月${d.day}日(${const ['月', '火', '水', '木', '金', '土', '日'][d.weekday - 1]})'
                            : '${const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d.weekday - 1]} ${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
                        style: const TextStyle(color: AppTheme.textMedium),
                      ),
                    ),
                    if (goal != null && all[d]! >= goal)
                      const Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: Icon(
                          Icons.check_circle,
                          size: 16,
                          color: AppTheme.successGreen,
                        ),
                      ),
                    Text(
                      '${formatSteps(all[d]!)}${t.tr('歩', '')}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (days.length > _listLimit)
            Center(
              child: TextButton(
                key: const Key('steps_show_all'),
                onPressed: () => setState(() => _showAll = !_showAll),
                child: Text(
                  _showAll
                      ? t.tr(
                          '最近の$_listLimit日だけ表示',
                          'Show recent $_listLimit only',
                        )
                      : t.tr(
                          'すべて表示(${days.length}日)',
                          'Show all (${days.length} days)',
                        ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
