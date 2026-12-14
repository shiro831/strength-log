import 'package:flutter/material.dart';

import '../data/models/taxonomy.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';
import 'muscle_label.dart';

/// Month calendar (weeks run Monday..Sunday) with a flame on every day that
/// has a finished workout and today highlighted. Tapping a trained day
/// reports it through [onSelect]; tapping the selected day again clears it.
class HistoryCalendar extends StatefulWidget {
  const HistoryCalendar({
    super.key,
    required this.trainedDays,
    required this.t,
    required this.month,
    required this.onMonthChanged,
    required this.selected,
    required this.onSelect,
    this.muscles = const {},
    this.planned = const {},
    this.onEditDay,
    this.futureMonths = 0,
    this.now,
  });

  /// First day of the month shown; the owner keeps it so that the list below
  /// can follow the calendar.
  final DateTime month;
  final ValueChanged<DateTime> onMonthChanged;

  /// Dates (year, month, day only) that have a finished workout.
  final Set<DateTime> trainedDays;

  /// Body parts trained per day (shown under the flame).
  final Map<DateTime, List<MuscleGroup>> muscles;

  /// Proposed training days from the plan (shown until they are trained).
  final Map<DateTime, List<MuscleGroup>> planned;

  /// Called when a day that is today or later (and not yet trained) is
  /// tapped, so the owner can edit its plan. Null = those days are inert.
  final ValueChanged<DateTime>? onEditDay;

  /// How many months after the current one can be browsed (for planning).
  final int futureMonths;
  final Strings t;
  final DateTime? selected;
  final ValueChanged<DateTime?> onSelect;
  final DateTime? now;

  @override
  State<HistoryCalendar> createState() => _HistoryCalendarState();
}

class _HistoryCalendarState extends State<HistoryCalendar> {
  DateTime get _month => widget.month;

  DateTime get _today => widget.now ?? DateTime.now();

  void _shift(int d) =>
      widget.onMonthChanged(DateTime(_month.year, _month.month + d, 1));

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final today = DateTime(_today.year, _today.month, _today.day);
    final names = t.ja
        ? const ['月', '火', '水', '木', '金', '土', '日']
        : const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final lead = _month.weekday - 1; // blanks before the 1st
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final rows = ((lead + daysInMonth) / 7).ceil();
    final title = t.ja
        ? '${_month.year}年${_month.month}月'
        : '${_month.year}-${_month.month.toString().padLeft(2, '0')}';
    final monthCount = widget.trainedDays
        .where((d) => d.year == _month.year && d.month == _month.month)
        .length;
    final lastMonth = DateTime(
      today.year,
      today.month + widget.futureMonths,
      1,
    );

    return Container(
      key: const Key('history_calendar'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                key: const Key('cal_prev'),
                icon: const Icon(Icons.chevron_left),
                onPressed: () => _shift(-1),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      title,
                      key: const Key('cal_title'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textDark,
                      ),
                    ),
                    Text(
                      t.tr('トレーニング $monthCount日', '$monthCount workout days'),
                      key: const Key('cal_count'),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.textMedium,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: const Key('cal_next'),
                icon: const Icon(Icons.chevron_right),
                onPressed: _month.isBefore(lastMonth) ? () => _shift(1) : null,
              ),
            ],
          ),
          Row(
            children: [
              for (final n in names)
                Expanded(
                  child: Center(
                    child: Text(
                      n,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.textMedium,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          for (var r = 0; r < rows; r++)
            Row(
              children: [
                for (var c = 0; c < 7; c++)
                  Expanded(
                    child: _cell(r * 7 + c - lead + 1, daysInMonth, today),
                  ),
              ],
            ),
          if (widget.onEditDay != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                t.tr(
                  '今日以降の日付をタップすると予定を編集できます',
                  'Tap today or a later day to edit its plan',
                ),
                key: const Key('cal_edit_hint'),
                style: const TextStyle(
                  fontSize: 11,
                  color: AppTheme.textMedium,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _cell(int day, int daysInMonth, DateTime today) {
    if (day < 1 || day > daysInMonth) return const SizedBox(height: 54);
    final date = DateTime(_month.year, _month.month, day);
    final trained = widget.trainedDays.contains(date);
    final plannedGroups = trained ? null : widget.planned[date];
    final isPlanned = plannedGroups != null && !date.isBefore(today);
    final isToday = date == today;
    final isSel = widget.selected == date;
    final future = date.isAfter(today);
    return GestureDetector(
      key: Key('cal_day_$day'),
      behavior: HitTestBehavior.opaque,
      onTap: trained
          ? () => widget.onSelect(isSel ? null : date)
          : (widget.onEditDay != null && !date.isBefore(today)
                ? () => widget.onEditDay!(date)
                : null),
      child: SizedBox(
        height: 54,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSel
                    ? AppTheme.warningAmber.withValues(alpha: 0.30)
                    : (trained
                          ? AppTheme.warningAmber.withValues(alpha: 0.14)
                          : (isPlanned || isToday
                                ? AppTheme.primarySoft
                                : null)),
                border: isToday
                    ? Border.all(color: AppTheme.primary, width: 2.5)
                    : (isPlanned
                          ? Border.all(color: AppTheme.primaryLight, width: 1.5)
                          : null),
              ),
              child: trained
                  ? const Icon(
                      Icons.local_fire_department,
                      color: AppTheme.warningAmber,
                      size: 22,
                    )
                  : isPlanned
                  ? const Icon(
                      Icons.fitness_center,
                      key: Key('cal_planned_icon'),
                      color: AppTheme.primary,
                      size: 18,
                    )
                  : Text(
                      '$day',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
                        color: isToday
                            ? AppTheme.primary
                            : (future
                                  ? AppTheme.textLight
                                  : AppTheme.textMedium),
                      ),
                    ),
            ),
            if (trained)
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: MuscleLabel(
                  key: Key('cal_muscle_$day'),
                  groups: widget.muscles[date] ?? const [],
                  ja: widget.t.ja,
                ),
              )
            else if (isPlanned)
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: MuscleLabel(
                  key: Key('cal_plan_$day'),
                  groups: plannedGroups,
                  ja: widget.t.ja,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
