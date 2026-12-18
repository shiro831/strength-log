import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../data/app_database.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';

const int kMaxSteps = 200000;

String formatSteps(int n) => NumberFormat('#,###').format(n);

DateTime _dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

/// Home card for the hand-entered daily step count: today's number, a 7-day
/// average and a small bar for each of the last seven days. Tapping opens
/// [showStepsDialog].
class StepsCard extends StatelessWidget {
  const StepsCard({super.key, required this.db, required this.t, this.now});

  final AppDatabase db;
  final Strings t;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final today = _dayOf(now ?? DateTime.now());
    final all = db.allSteps();
    final days = [
      for (var i = 6; i >= 0; i--) today.subtract(Duration(days: i)),
    ];
    final values = [for (final d in days) all[d]];
    final todaySteps = values.last;
    final entered = values.whereType<int>().toList();
    final avg = entered.isEmpty
        ? null
        : (entered.reduce((a, b) => a + b) / entered.length).round();
    final maxV = entered.isEmpty ? 1 : entered.reduce((a, b) => a > b ? a : b);

    return InkWell(
      key: const Key('steps_card'),
      borderRadius: BorderRadius.circular(12),
      onTap: () => showStepsDialog(context, db, t, today: today),
      child: Container(
        decoration: AppTheme.cardDecoration(),
        padding: const EdgeInsets.all(16),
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
                  t.tr('今日の歩数', "Today's steps"),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const Spacer(),
                Icon(
                  todaySteps == null ? Icons.add_circle_outline : Icons.edit,
                  size: 20,
                  color: AppTheme.primary,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (todaySteps == null)
                  Text(
                    t.tr('未入力', 'Not entered'),
                    key: const Key('steps_today'),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textLight,
                    ),
                  )
                else ...[
                  Text(
                    formatSteps(todaySteps),
                    key: const Key('steps_today'),
                    style: const TextStyle(
                      fontSize: 30,
                      height: 1.0,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.deepBlue,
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
            const SizedBox(height: 12),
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
                        isToday: i == days.length - 1,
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
    required this.isToday,
  });

  final int? value;
  final double frac;
  final String label;
  final bool isToday;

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
                : (isToday ? AppTheme.primary : AppTheme.primaryLight),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
            color: isToday ? AppTheme.primary : AppTheme.textMedium,
          ),
        ),
      ],
    );
  }
}

/// Enter (or clear) the step count for today or yesterday.
Future<void> showStepsDialog(
  BuildContext context,
  AppDatabase db,
  Strings t, {
  DateTime? today,
}) async {
  final base = _dayOf(today ?? DateTime.now());
  final result = await showDialog<_StepsResult>(
    context: context,
    builder: (_) => _StepsDialog(db: db, t: t, today: base),
  );
  if (result == null) return;
  await db.setSteps(result.day, result.steps);
}

class _StepsResult {
  const _StepsResult(this.day, this.steps);
  final DateTime day;
  final int? steps;
}

class _StepsDialog extends StatefulWidget {
  const _StepsDialog({required this.db, required this.t, required this.today});
  final AppDatabase db;
  final Strings t;
  final DateTime today;

  @override
  State<_StepsDialog> createState() => _StepsDialogState();
}

class _StepsDialogState extends State<_StepsDialog> {
  late final TextEditingController _c;
  var _yesterday = false;
  String? _error;

  DateTime get _day => _yesterday
      ? widget.today.subtract(const Duration(days: 1))
      : widget.today;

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
    return AlertDialog(
      title: Text(t.tr('歩数を記録', 'Log steps')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SegmentedButton<bool>(
            key: const Key('steps_day_toggle'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: false, label: Text(t.tr('今日', 'Today'))),
              ButtonSegment(value: true, label: Text(t.tr('昨日', 'Yesterday'))),
            ],
            selected: {_yesterday},
            onSelectionChanged: (s) => setState(() {
              _yesterday = s.first;
              _error = null;
              _c.text = _existing()?.toString() ?? '';
            }),
          ),
          const SizedBox(height: 14),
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
              helperText: t.tr(
                'Google Healthアプリの歩数を入力',
                'Copy it from the Google Health app',
              ),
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
