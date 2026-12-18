import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../data/app_database.dart';
import '../data/steps_stats.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';
import 'steps_screen.dart';

const int kMaxSteps = 200000;

String formatSteps(int n) => NumberFormat('#,###').format(n);

/// Compact form for tight spots (calendar cells, chart ticks): 850, 8.4k.
String compactSteps(num n) {
  if (n < 1000) return n.round().toString();
  final k = n / 1000;
  final s = k.toStringAsFixed(1);
  return '${s.endsWith('.0') ? s.substring(0, s.length - 2) : s}k';
}

DateTime _dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

/// Home card for the hand-entered daily step count. A day's total is only
/// known once the day is over, so the headline is yesterday's count; today's
/// is shown only once it has been entered. Also shows the goal streak (up to
/// yesterday) and a small bar for each of the last seven days. Tapping the
/// card opens [StepsScreen]; the round button opens [showStepsDialog].
class StepsCard extends StatelessWidget {
  const StepsCard({super.key, required this.db, required this.t, this.now});

  final AppDatabase db;
  final Strings t;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final today = _dayOf(now ?? DateTime.now());
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final all = db.allSteps();
    final goal = db.stepsGoal;
    final todaySteps = all[today];
    final ySteps = all[yesterday];
    // The window ends on today only when today has already been entered.
    final endDay = todaySteps != null ? today : yesterday;
    final days = [
      for (var i = 6; i >= 0; i--)
        DateTime(endDay.year, endDay.month, endDay.day - i),
    ];
    final values = [for (final d in days) all[d]];
    final entered = values.whereType<int>().toList();
    final avg = entered.isEmpty
        ? null
        : (entered.reduce((a, b) => a + b) / entered.length).round();
    var maxV = entered.isEmpty ? 1 : entered.reduce((a, b) => a > b ? a : b);
    if (goal != null && goal > maxV) maxV = goal;
    final streak = goal == null ? 0 : stepsStreak(all, goal, today);

    return InkWell(
      key: const Key('steps_card'),
      borderRadius: BorderRadius.circular(12),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => StepsScreen(db: db, now: now),
        ),
      ),
      child: Container(
        decoration: AppTheme.cardDecoration(),
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.directions_walk,
                  size: 20,
                  color: AppTheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  t.tr('歩数', 'Steps'),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const Spacer(),
                IconButton(
                  key: const Key('steps_add'),
                  tooltip: t.tr('歩数を記録', 'Log steps'),
                  icon: Icon(
                    ySteps == null || todaySteps == null
                        ? Icons.add_circle_outline
                        : Icons.edit,
                    color: AppTheme.primary,
                  ),
                  onPressed: () => showStepsDialog(
                    context,
                    db,
                    t,
                    today: today,
                    day: defaultStepsDay(all, today),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        t.tr('昨日', 'Yesterday'),
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textMedium,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (ySteps == null)
                        Text(
                          t.tr('未入力', 'Not entered'),
                          key: const Key('steps_yesterday'),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textLight,
                          ),
                        )
                      else ...[
                        Text(
                          formatSteps(ySteps),
                          key: const Key('steps_yesterday'),
                          style: TextStyle(
                            fontSize: 30,
                            height: 1.0,
                            fontWeight: FontWeight.w800,
                            color: goal != null && ySteps >= goal
                                ? AppTheme.successGreen
                                : AppTheme.deepBlue,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            t.tr('歩', 'steps'),
                            style: const TextStyle(color: AppTheme.textMedium),
                          ),
                        ),
                      ],
                      const Spacer(),
                      if (avg != null)
                        Text(
                          t.tr(
                            '7日平均 ${formatSteps(avg)}歩',
                            '7-day avg ${formatSteps(avg)}',
                          ),
                          key: const Key('steps_avg'),
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textMedium,
                          ),
                        ),
                    ],
                  ),
                  if (todaySteps != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      t.tr(
                        '今日 ${formatSteps(todaySteps)}歩',
                        'Today ${formatSteps(todaySteps)} steps',
                      ),
                      key: const Key('steps_today'),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textMedium,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  _goalLine(goal, streak),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 52,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (var i = 0; i < days.length; i++)
                          Expanded(
                            child: _Bar(
                              key: Key('steps_bar_$i'),
                              value: values[i],
                              frac: values[i] == null ? 0 : values[i]! / maxV,
                              label: _wd(days[i], t.ja),
                              reached:
                                  goal != null &&
                                  values[i] != null &&
                                  values[i]! >= goal,
                              isLast: i == days.length - 1,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _goalLine(int? goal, int streak) {
    if (goal == null) {
      return Text(
        t.tr('目標歩数を決めると連続日数が表示されます', 'Set a step goal to see your streak'),
        key: const Key('steps_no_goal'),
        style: const TextStyle(fontSize: 12, color: AppTheme.textMedium),
      );
    }
    return Row(
      children: [
        Icon(
          Icons.local_fire_department,
          size: 18,
          color: streak > 0 ? AppTheme.warningAmber : AppTheme.textLight,
        ),
        const SizedBox(width: 4),
        Text(
          t.tr('$streak日連続', '$streak-day streak'),
          key: const Key('steps_streak'),
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: streak > 0 ? AppTheme.warningAmber : AppTheme.textMedium,
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            t.tr(
              '(昨日まで・目標 ${formatSteps(goal)}歩)',
              '(through yesterday, goal ${formatSteps(goal)})',
            ),
            key: const Key('steps_goal_text'),
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: AppTheme.textMedium),
          ),
        ),
      ],
    );
  }

  static String _wd(DateTime d, bool ja) => (ja
      ? const ['月', '火', '水', '木', '金', '土', '日']
      : const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])[d.weekday - 1];
}

class _Bar extends StatelessWidget {
  const _Bar({
    super.key,
    required this.value,
    required this.frac,
    required this.label,
    required this.reached,
    required this.isLast,
  });

  final int? value;
  final double frac;
  final String label;
  final bool reached;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final h = value == null ? 3.0 : 4 + 26 * frac;
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Container(
          width: 14,
          height: h,
          decoration: BoxDecoration(
            color: value == null
                ? AppTheme.textLight.withValues(alpha: 0.35)
                : (reached ? AppTheme.successGreen : AppTheme.primaryLight),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isLast ? FontWeight.bold : FontWeight.normal,
            color: isLast ? AppTheme.primary : AppTheme.textMedium,
          ),
        ),
      ],
    );
  }
}

/// Enter (or clear) the step count for any past day (or today). Opens on
/// [day] (default today); the arrows and the date button move to other days.
Future<void> showStepsDialog(
  BuildContext context,
  AppDatabase db,
  Strings t, {
  DateTime? today,
  DateTime? day,
}) async {
  final base = _dayOf(today ?? DateTime.now());
  final result = await showDialog<_StepsResult>(
    context: context,
    builder: (_) =>
        _StepsDialog(db: db, t: t, today: base, initialDay: day ?? base),
  );
  if (result == null) return;
  await db.setSteps(result.day, result.steps);
}

/// Dialog to set (or clear) the daily step goal.
Future<void> showStepsGoalDialog(
  BuildContext context,
  AppDatabase db,
  Strings t,
) async {
  final c = TextEditingController(text: (db.stepsGoal ?? 8000).toString());
  final result = await showDialog<int>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t.tr('目標歩数', 'Daily step goal')),
      content: TextField(
        key: const Key('steps_goal_input'),
        controller: c,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onSubmitted: (_) => Navigator.pop(ctx, int.tryParse(c.text.trim())),
        decoration: InputDecoration(
          suffixText: t.tr('歩 / 日', 'steps / day'),
          helperText: t.tr(
            '空欄で保存すると目標を解除します',
            'Leave empty to remove the goal',
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t.cancel)),
        TextButton(
          key: const Key('steps_goal_save'),
          onPressed: () {
            final v = int.tryParse(c.text.trim());
            Navigator.pop(
              ctx,
              (v == null || v <= 0) ? 0 : v.clamp(1, kMaxSteps),
            );
          },
          child: Text(t.save),
        ),
      ],
    ),
  );
  c.dispose();
  if (result == null) return;
  await db.setStepsGoal(result == 0 ? null : result);
}

class _StepsResult {
  const _StepsResult(this.day, this.steps);
  final DateTime day;
  final int? steps;
}

class _StepsDialog extends StatefulWidget {
  const _StepsDialog({
    required this.db,
    required this.t,
    required this.today,
    required this.initialDay,
  });
  final AppDatabase db;
  final Strings t;
  final DateTime today;
  final DateTime initialDay;

  @override
  State<_StepsDialog> createState() => _StepsDialogState();
}

class _StepsDialogState extends State<_StepsDialog> {
  late final TextEditingController _c;
  late DateTime _day = _dayOf(widget.initialDay);
  String? _error;

  @override
  void initState() {
    super.initState();
    _c = TextEditingController(text: _existing()?.toString() ?? '');
  }

  int? _existing() => widget.db.stepsOn(_day);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _goTo(DateTime d) {
    final day = _dayOf(d);
    if (day.isAfter(widget.today)) return;
    setState(() {
      _day = day;
      _error = null;
      _c.text = _existing()?.toString() ?? '';
    });
  }

  void _shift(int delta) =>
      _goTo(DateTime(_day.year, _day.month, _day.day + delta));

  Future<void> _pick() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2000),
      lastDate: widget.today,
    );
    if (picked != null) _goTo(picked);
  }

  String _label() {
    final t = widget.t;
    final wd = (t.ja
        ? const ['月', '火', '水', '木', '金', '土', '日']
        : const [
            'Mon',
            'Tue',
            'Wed',
            'Thu',
            'Fri',
            'Sat',
            'Sun',
          ])[_day.weekday - 1];
    final base = t.ja
        ? '${_day.year}年${_day.month}月${_day.day}日($wd)'
        : '$wd ${_day.year}-${_day.month.toString().padLeft(2, '0')}-${_day.day.toString().padLeft(2, '0')}';
    final diff = widget.today.difference(_day).inDays;
    if (diff == 0) return '${t.tr('今日', 'Today')} $base';
    if (diff == 1) return '${t.tr('昨日', 'Yesterday')} $base';
    return base;
  }

  void _save() {
    final text = _c.text.trim();
    if (text.isEmpty) {
      setState(() => _error = widget.t.tr('歩数を入力してください', 'Enter a number'));
      return;
    }
    final v = int.tryParse(text);
    if (v == null || v <= 0 || v > kMaxSteps) {
      setState(
        () => _error = widget.t.tr(
          '1〜$kMaxSteps の数字で入力してください',
          'Enter a number from 1 to $kMaxSteps',
        ),
      );
      return;
    }
    Navigator.pop(context, _StepsResult(_day, v));
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final isToday = _day == widget.today;
    return AlertDialog(
      title: Text(t.tr('歩数を記録', 'Log steps')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                key: const Key('steps_day_prev'),
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_left),
                onPressed: () => _shift(-1),
              ),
              Expanded(
                child: TextButton(
                  key: const Key('steps_day_pick'),
                  onPressed: _pick,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _label(),
                      key: const Key('steps_day_label'),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                key: const Key('steps_day_next'),
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_right),
                onPressed: isToday ? null : () => _shift(1),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            key: const Key('steps_input'),
            controller: _c,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onSubmitted: (_) => _save(),
            decoration: InputDecoration(
              suffixText: t.tr('歩', 'steps'),
              errorText: _error,
              helperText: isToday
                  ? t.tr(
                      '今日の歩数は一日が終わってから入力してもOK',
                      "Today's total can wait until the day is over",
                    )
                  : t.tr(
                      'Google Healthアプリの歩数を入力',
                      'Copy it from the Google Health app',
                    ),
              helperMaxLines: 2,
            ),
          ),
        ],
      ),
      actions: [
        if (_existing() != null)
          TextButton(
            key: const Key('steps_delete'),
            onPressed: () => Navigator.pop(context, _StepsResult(_day, null)),
            child: Text(
              t.tr('削除', 'Delete'),
              style: const TextStyle(color: AppTheme.errorRed),
            ),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.cancel),
        ),
        TextButton(
          key: const Key('steps_save'),
          onPressed: _save,
          child: Text(t.save),
        ),
      ],
    );
  }
}
