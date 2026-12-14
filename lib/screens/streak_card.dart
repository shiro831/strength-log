import 'package:flutter/material.dart';

import '../data/models/taxonomy.dart';
import '../data/training_stats.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';
import 'muscle_label.dart';

/// Top-of-home card: weekly streak, pace, this/last month and a short message.
class StreakCard extends StatelessWidget {
  const StreakCard({
    super.key,
    required this.stats,
    required this.t,
    this.now,
    this.muscles = const {},
  });
  final TrainingStats stats;

  /// Body parts trained per day (shown under the week's flames).
  final Map<DateTime, List<MuscleGroup>> muscles;
  final Strings t;

  /// Defaults to the current time; injectable for tests.
  final DateTime? now;

  String _pace() {
    final p = stats.paceSessionsPerWeek;
    final v = p == p.roundToDouble()
        ? p.toStringAsFixed(0)
        : p.toStringAsFixed(1);
    return v;
  }

  ({String text, IconData icon, Color color}) _message() {
    final s = stats;
    switch (s.message) {
      case PaceMessage.noData:
        return (
          text: t.tr(
            '最初の1回を記録して、連続週をスタートしよう',
            'Log your first workout to start a streak',
          ),
          icon: Icons.flag_outlined,
          color: AppTheme.primary,
        );
      case PaceMessage.trainedToday:
        return (
          text: s.streakWeeks >= 2
              ? t.tr(
                  '今日もお疲れさま! ${s.streakWeeks}週連続、いい流れです',
                  'Nice work today! ${s.streakWeeks} weeks in a row',
                )
              : t.tr('今日もお疲れさま! この調子で続けよう', 'Nice work today! Keep it going'),
          icon: Icons.celebration_outlined,
          color: AppTheme.successGreen,
        );
      case PaceMessage.streakAtRisk:
        return (
          text: t.tr(
            '今週はまだ0回。今週中に1回やれば${s.streakWeeks}週連続が続きます(残り${s.daysLeftInWeek}日)',
            'No workout yet this week. One more keeps your ${s.streakWeeks}-week streak (${s.daysLeftInWeek} days left)',
          ),
          icon: Icons.local_fire_department_outlined,
          color: AppTheme.warningAmber,
        );
      case PaceMessage.streakAlive:
        return (
          text: t.tr(
            '今週もまだ余裕あり。1回やれば${s.streakWeeks + 1}週連続です',
            'Plenty of time this week. One workout makes it ${s.streakWeeks + 1} weeks',
          ),
          icon: Icons.trending_up,
          color: AppTheme.primary,
        );
      case PaceMessage.streakBroken:
        return (
          text: t.tr(
            '連続は途切れましたが、1回やればまた1週目から再スタート',
            'The streak ended - one workout starts a new one',
          ),
          icon: Icons.refresh,
          color: AppTheme.primary,
        );
      case PaceMessage.goodPace:
        return (
          text: t.tr(
            'いいペース! 週${_pace()}回のペースを維持できています',
            'Great pace! Averaging ${_pace()} workouts a week',
          ),
          icon: Icons.thumb_up_alt_outlined,
          color: AppTheme.successGreen,
        );
      case PaceMessage.steadyPace:
        return (
          text: t.tr(
            'コンスタントに続いています(週${_pace()}回ペース)',
            'Steady - about ${_pace()} workouts a week',
          ),
          icon: Icons.check_circle_outline,
          color: AppTheme.primary,
        );
      case PaceMessage.lowPace:
        return (
          text: t.tr(
            'ペースは週${_pace()}回。まずは週1回を目標に',
            'About ${_pace()} a week - aim for one a week first',
          ),
          icon: Icons.directions_walk,
          color: AppTheme.warningAmber,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = stats;
    final m = _message();
    final diff = s.thisMonth - s.lastMonth;
    return Container(
      key: const Key('streak_card'),
      decoration: AppTheme.cardDecoration(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Icon(
                Icons.local_fire_department,
                color: s.streakWeeks > 0
                    ? AppTheme.warningAmber
                    : AppTheme.textLight,
                size: 34,
              ),
              const SizedBox(width: 6),
              Text(
                '${s.streakWeeks}',
                key: const Key('streak_weeks'),
                style: const TextStyle(
                  fontSize: 38,
                  height: 1.0,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.deepBlue,
                ),
              ),
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  t.tr('週連続', 'week streak'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.deepBlue,
                  ),
                ),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: t.tr('累計 ', 'Total '),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.textMedium,
                            ),
                          ),
                          TextSpan(
                            text: '${s.totalDays}',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primary,
                            ),
                          ),
                          TextSpan(
                            text: t.tr(' 日', ' days'),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.textMedium,
                            ),
                          ),
                        ],
                      ),
                      key: const Key('total_days'),
                    ),
                    if (s.bestStreakWeeks > 0)
                      Text(
                        t.tr(
                          '最長 ${s.bestStreakWeeks}週',
                          'Best ${s.bestStreakWeeks} wk',
                        ),
                        key: const Key('streak_best'),
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textMedium,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _WeekStrip(
            stats: s,
            t: t,
            today: now ?? DateTime.now(),
            muscles: muscles,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _Cell(
                key: const Key('pace_value'),
                value: s.totalSessions == 0 ? '-' : _pace(),
                unit: t.tr('回/週', '/wk'),
                label: t.tr(
                  s.paceWeeks == 0 ? 'ペース(今週)' : '直近${s.paceWeeks}週のペース',
                  s.paceWeeks == 0
                      ? 'Pace (this wk)'
                      : 'Last ${s.paceWeeks}-wk pace',
                ),
              ),
              _Cell(
                key: const Key('month_this'),
                value: '${s.thisMonth}',
                unit: t.tr('回', ''),
                label: t.tr('今月', 'This month'),
                badge: s.lastMonth == 0 && s.thisMonth == 0
                    ? null
                    : (diff == 0 ? '±0' : (diff > 0 ? '+$diff' : '$diff')),
                badgeColor: diff > 0
                    ? AppTheme.successGreen
                    : (diff < 0 ? AppTheme.textMedium : AppTheme.textLight),
              ),
              _Cell(
                key: const Key('month_last'),
                value: '${s.lastMonth}',
                unit: t.tr('回', ''),
                label: t.tr('先月', 'Last month'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            key: const Key('streak_message'),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: m.color.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(m.icon, size: 20, color: m.color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    m.text,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textDark,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({
    super.key,
    required this.value,
    required this.unit,
    required this.label,
    this.badge,
    this.badgeColor,
  });
  final String value;
  final String unit;
  final String label;
  final String? badge;
  final Color? badgeColor;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              value,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            if (unit.isNotEmpty)
              Text(
                ' $unit',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textMedium,
                ),
              ),
            if (badge != null) ...[
              const SizedBox(width: 6),
              Text(
                badge!,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: badgeColor,
                ),
              ),
            ],
          ],
        ),
        Text(
          label,
          style: const TextStyle(color: AppTheme.textMedium, fontSize: 12),
        ),
      ],
    ),
  );
}

/// Monday..Sunday of this week: a flame on every day with a workout, and
/// today highlighted.
class _WeekStrip extends StatelessWidget {
  const _WeekStrip({
    required this.stats,
    required this.t,
    required this.today,
    required this.muscles,
  });
  final Map<DateTime, List<MuscleGroup>> muscles;
  final TrainingStats stats;
  final Strings t;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final names = t.ja
        ? const ['月', '火', '水', '木', '金', '土', '日']
        : const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final todayIdx = today.weekday - 1;
    return Row(
      key: const Key('week_strip'),
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: _DayCell(
              key: Key('week_day_$i'),
              label: names[i],
              date: DateTime(
                stats.weekStart.year,
                stats.weekStart.month,
                stats.weekStart.day + i,
              ),
              trained: stats.weekTrained[i],
              groups:
                  muscles[DateTime(
                    stats.weekStart.year,
                    stats.weekStart.month,
                    stats.weekStart.day + i,
                  )] ??
                  const [],
              ja: t.ja,
              isToday: i == todayIdx,
              isFuture: i > todayIdx,
            ),
          ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    super.key,
    required this.label,
    required this.date,
    required this.trained,
    required this.isToday,
    required this.isFuture,
    required this.groups,
    required this.ja,
  });
  final List<MuscleGroup> groups;
  final bool ja;
  final String label;
  final DateTime date;
  final bool trained;
  final bool isToday;
  final bool isFuture;

  @override
  Widget build(BuildContext context) {
    final Color circle = trained
        ? AppTheme.warningAmber.withValues(alpha: 0.16)
        : Colors.transparent;
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
            color: isToday ? AppTheme.primary : AppTheme.textMedium,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isToday && !trained ? AppTheme.primarySoft : circle,
            border: isToday
                ? Border.all(color: AppTheme.primary, width: 2.5)
                : null,
          ),
          child: trained
              ? const Icon(
                  Icons.local_fire_department,
                  color: AppTheme.warningAmber,
                  size: 24,
                )
              : Text(
                  '${date.day}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
                    color: isToday
                        ? AppTheme.primary
                        : (isFuture ? AppTheme.textLight : AppTheme.textMedium),
                  ),
                ),
        ),
        SizedBox(height: 3),
        MuscleLabel(
          key: Key('week_muscle_${date.day}'),
          groups: trained ? groups : const [],
          ja: ja,
        ),
      ],
    );
  }
}
