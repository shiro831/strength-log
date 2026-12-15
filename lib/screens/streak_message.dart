import 'package:flutter/material.dart';

import '../data/training_stats.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';

/// Weekly pace, e.g. "2" or "2.5".
String paceText(TrainingStats stats) {
  final p = stats.paceSessionsPerWeek;
  final v = p == p.roundToDouble()
      ? p.toStringAsFixed(0)
      : p.toStringAsFixed(1);
  return v;
}

({String text, IconData icon, Color color}) paceMessage(
  TrainingStats stats,
  Strings t,
) {
  final s = stats;
  final pace = paceText(stats);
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
          'いいペース! 週$pace回のペースを維持できています',
          'Great pace! Averaging $pace workouts a week',
        ),
        icon: Icons.thumb_up_alt_outlined,
        color: AppTheme.successGreen,
      );
    case PaceMessage.steadyPace:
      return (
        text: t.tr(
          'コンスタントに続いています(週$pace回ペース)',
          'Steady - about $pace workouts a week',
        ),
        icon: Icons.check_circle_outline,
        color: AppTheme.primary,
      );
    case PaceMessage.lowPace:
      return (
        text: t.tr(
          'ペースは週$pace回。まずは週1回を目標に',
          'About $pace a week - aim for one a week first',
        ),
        icon: Icons.directions_walk,
        color: AppTheme.warningAmber,
      );
  }
}
