import 'package:flutter/material.dart';

import '../data/models/taxonomy.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';
import 'muscle_label.dart';
import 'steps_card.dart' show compactSteps, formatSteps;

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
    this.onMoveDay,
    this.futureMonths = 0,
    this.now,
    this.steps = const {},
    this.stepsGoal,
    this.onEditSteps,
  });

  /// Hand-entered step counts per day, shown under the day.
  final Map<DateTime, int> steps;

  /// Days at or above this are drawn in green.
  final int? stepsGoal;

  /// Called to edit a day's steps: tapping a past day without a workout, or
  /// long-pressing any day up to today. Null = steps are display-only.
  final ValueChanged<DateTime>? onEditSteps;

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

  /// Called when a planned day is long-pressed and dropped on another day
  /// (today or later, not trained). Null = dragging is off.
  final void Function(DateTime from, DateTime to)? onMoveDay;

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
    final stepVals = [
      for (final e in widget.steps.entries)
        if (e.key.year == _month.year && e.key.month == _month.month) e.value,
    ];
    final stepsAvg = stepVals.isEmpty
        ? null
        : (stepVals.reduce((a, b) => a + b) / stepVals.length).round();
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
                      t.tr(
                        'トレーニング $monthCount日${stepsAvg == null ? '' : ' ・ 歩数平均 ${formatSteps(stepsAvg)}'}',
                        '$monthCount workout days${stepsAvg == null ? '' : ' · avg ${formatSteps(stepsAvg)} steps'}',
                      ),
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
          if (widget.steps.isNotEmpty || widget.onEditSteps != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                t.tr(
                  '日付の下の数字は歩数(緑は目標達成)。長押しで歩数を入力',
                  'Numbers under days are steps (green = goal). Long-press to enter steps',
                ),
                key: const Key('cal_steps_hint'),
                style: const TextStyle(
                  fontSize: 11,
                  color: AppTheme.textMedium,
                ),
              ),
            ),
          if (widget.onEditDay != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                t.tr(
                  '日付をタップで予定を編集、予定日を長押ししてドラッグで移動',
                  'Tap a day to edit; long-press a planned day and drag to move',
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
    final cellH = widget.steps.isEmpty ? 54.0 : 68.0;
    if (day < 1 || day > daysInMonth) return SizedBox(height: cellH);
    final date = DateTime(_month.year, _month.month, day);
    final trained = widget.trainedDays.contains(date);
    final plannedGroups = trained ? null : widget.planned[date];
    final isPlanned = plannedGroups != null && !date.isBefore(today);
    final isToday = date == today;
    final isSel = widget.selected == date;
    final future = date.isAfter(today);
    final stepVal = widget.steps[date];
    final cell = GestureDetector(
      key: Key('cal_day_$day'),
      behavior: HitTestBehavior.opaque,
      onTap: trained
          ? () => widget.onSelect(isSel ? null : date)
          : (widget.onEditDay != null && !date.isBefore(today)
                ? () => widget.onEditDay!(date)
                : (widget.onEditSteps != null && date.isBefore(today)
                      ? () => widget.onEditSteps!(date)
                      : null)),
      onLongPress: widget.onEditSteps != null && !future
          ? () => widget.onEditSteps!(date)
          : null,
      child: SizedBox(
        height: cellH,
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
            if (widget.steps.isNotEmpty)
              SizedBox(
                height: 13,
                child: stepVal == null
                    ? null
                    : Text(
                        compactSteps(stepVal),
                        key: Key('cal_steps_$day'),
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 10,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          color:
                              widget.stepsGoal != null &&
                                  stepVal >= widget.stepsGoal!
                              ? AppTheme.successGreen
                              : AppTheme.primary,
                        ),
                      ),
              ),
          ],
        ),
      ),
    );

    final move = widget.onMoveDay;
    if (move == null) return cell;
    final canDrop = !trained && !date.isBefore(today);
    Widget result = cell;
    if (isPlanned) {
      result = LongPressDraggable<DateTime>(
        key: Key('cal_drag_$day'),
        data: date,
        delay: const Duration(milliseconds: 250),
        feedback: Material(
          color: Colors.transparent,
          child: Container(
            width: 44,
            height: 56,
            decoration: BoxDecoration(
              color: AppTheme.primarySoft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.primary, width: 2),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.fitness_center,
                  color: AppTheme.primary,
                  size: 18,
                ),
                MuscleLabel(groups: plannedGroups, ja: widget.t.ja),
              ],
            ),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.3, child: cell),
        child: cell,
      );
    }
    return DragTarget<DateTime>(
      key: Key('cal_drop_$day'),
      onWillAcceptWithDetails: (d) => canDrop && d.data != date,
      onAcceptWithDetails: (d) => move(d.data, date),
      builder: (context, candidates, _) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: candidates.isNotEmpty
              ? AppTheme.primary.withValues(alpha: 0.12)
              : null,
        ),
        child: result,
      ),
    );
  }
}
