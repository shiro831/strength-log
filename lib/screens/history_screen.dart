import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_database.dart';
import '../data/models/taxonomy.dart';
import '../data/models/workout_session.dart';
import '../data/strength_calc.dart';
import '../data/training_stats.dart';
import '../l10n/format.dart';
import '../l10n/strings.dart';
import '../session/session_controller.dart';
import '../theme/app_theme.dart';
import 'history_calendar.dart';
import 'progress_screen.dart';
import 'routines_screen.dart';
import 'today_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  bool _showProgress = false;
  DateTime? _day; // calendar day filter (inside the shown month)
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month, 1);

  static DateTime _d(DateTime x) => DateTime(x.year, x.month, x.day);

  @override
  Widget build(BuildContext context) {
    final db = context.watch<AppDatabase>();
    final s = db.settings;
    final t = Strings(s.isJa);
    final all = db.finishedSessions();
    final defs = db.exerciseMap();
    final trained = {for (final x in all) _d(x.startedAt)};
    final inMonth = all
        .where(
          (x) =>
              x.startedAt.year == _month.year &&
              x.startedAt.month == _month.month,
        )
        .toList();
    // A filter pointing at a day that no longer has workouts (deleted) is void.
    final day = (_day != null && trained.contains(_day)) ? _day : null;
    final sessions = day == null
        ? inMonth
        : inMonth.where((x) => _d(x.startedAt) == day).toList();

    final children = <Widget>[
      HistoryCalendar(
        trainedDays: trained,
        muscles: dayMuscleGroups(all, defs),
        planned: {for (final d in db.plannedDays()) d.date: d.groups},
        t: t,
        month: _month,
        onMonthChanged: (m) => setState(() {
          _month = m;
          _day = null; // a day filter never leaks into another month
        }),
        selected: day,
        onSelect: (d) => setState(() => _day = d),
      ),
    ];
    if (day != null) {
      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: InputChip(
              key: const Key('cal_filter_chip'),
              label: Text(
                t.tr(
                  '${day.month}月${day.day}日の記録',
                  'Workouts on ${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}',
                ),
              ),
              onDeleted: () => setState(() => _day = null),
            ),
          ),
        ),
      );
    }
    children.add(const SizedBox(height: 12));
    for (final x in sessions) {
      children.add(
        SessionTile(session: x, defs: defs, unit: s.unit, ja: s.isJa),
      );
    }
    if (sessions.isEmpty) {
      children.add(
        Padding(
          key: const Key('history_empty'),
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Center(
            child: Text(
              all.isEmpty
                  ? t.tr('まだ記録がありません', 'No workouts yet')
                  : t.tr('この月の記録はありません', 'No workouts this month'),
              style: const TextStyle(color: AppTheme.textMedium),
            ),
          ),
        ),
      );
    }

    final toggle = Padding(
      padding: const EdgeInsets.only(bottom: 12, top: 4),
      child: SegmentedButton<bool>(
        key: const Key('history_mode'),
        showSelectedIcon: false,
        segments: [
          ButtonSegment(
            value: false,
            icon: const Icon(Icons.calendar_month, size: 18),
            label: Text(t.tr('記録', 'Log')),
          ),
          ButtonSegment(
            value: true,
            icon: const Icon(Icons.show_chart, size: 18),
            label: Text(t.tr('進捗', 'Progress')),
          ),
        ],
        selected: {_showProgress},
        onSelectionChanged: (v) => setState(() => _showProgress = v.first),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: Text(t.tr('履歴', 'History'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          toggle,
          if (_showProgress) const ProgressView() else ...children,
        ],
      ),
    );
  }
}

/// Detail of one finished session: every set, actual rest, edit and delete.
class SessionDetailScreen extends StatelessWidget {
  const SessionDetailScreen({super.key, required this.sessionId});
  final String sessionId;

  Future<void> _delete(BuildContext context, Strings t) async {
    final db = context.read<AppDatabase>();
    final ctrl = context.read<SessionController>();
    final nav = Navigator.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.tr('この記録を削除しますか?', 'Delete this workout?')),
        content: Text(t.tr('元に戻せません。', 'This cannot be undone.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t.cancel),
          ),
          TextButton(
            key: const Key('confirm_delete_session'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              t.delete,
              style: const TextStyle(color: AppTheme.errorRed),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await db.deleteSession(sessionId);
    ctrl.refreshHistory();
    nav.pop();
  }

  Future<void> _editSet(
    BuildContext context,
    WorkoutSession s,
    int ei,
    int si,
  ) async {
    final db = context.read<AppDatabase>();
    final ctrl = context.read<SessionController>();
    final unit = db.settings.unit;
    final t = Strings(db.settings.isJa);
    final set = s.exercises[ei].sets[si];
    final wC = TextEditingController(text: formatWeight(set.weightKg, unit));
    final rC = TextEditingController(text: '${set.reps}');
    var warm = set.isWarmup;
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: Text(t.tr('セットを編集', 'Edit set')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('edit_weight'),
                controller: wC,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: InputDecoration(
                  labelText: '${t.weight} (${unit.label})',
                ),
              ),
              TextField(
                key: const Key('edit_reps'),
                controller: rC,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: t.reps),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: warm,
                onChanged: (v) => setSt(() => warm = v ?? false),
                title: Text(t.warmup),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t.cancel),
            ),
            TextButton(
              key: const Key('edit_save'),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(t.save),
            ),
          ],
        ),
      ),
    );
    final wText = wC.text;
    final rText = rC.text;
    wC.dispose();
    rC.dispose();
    if (res != true) return;
    final w = double.tryParse(wText.replaceAll(',', '.'));
    final r = int.tryParse(rText);
    if (w == null || r == null || r <= 0) return;
    final sets = [...s.exercises[ei].sets]
      ..[si] = set.copyWith(
        weightKg: displayToKg(w, unit),
        reps: r,
        isWarmup: warm,
      );
    final list = [...s.exercises]..[ei] = s.exercises[ei].copyWith(sets: sets);
    await db.saveSession(s.copyWith(exercises: list));
    ctrl.refreshHistory();
  }

  Future<void> _deleteSet(
    BuildContext context,
    WorkoutSession s,
    int ei,
    int si,
  ) async {
    final db = context.read<AppDatabase>();
    final ctrl = context.read<SessionController>();
    final sets = [...s.exercises[ei].sets]..removeAt(si);
    var list = [...s.exercises]..[ei] = s.exercises[ei].copyWith(sets: sets);
    list = list.where((e) => e.sets.isNotEmpty).toList();
    if (list.isEmpty) {
      await db.deleteSession(s.id);
      ctrl.refreshHistory();
      if (context.mounted) Navigator.pop(context);
      return;
    }
    await db.saveSession(s.copyWith(exercises: list));
    ctrl.refreshHistory();
  }

  @override
  Widget build(BuildContext context) {
    final db = context.watch<AppDatabase>();
    final st = db.settings;
    final t = Strings(st.isJa);
    final matches = db.allSessions().where((x) => x.id == sessionId);
    if (matches.isEmpty) {
      return Scaffold(appBar: AppBar(), body: const SizedBox());
    }
    final s = matches.first;
    final defs = db.exerciseMap();
    final rests = s.actualRestSeconds();
    final avgRest = rests.isEmpty
        ? null
        : (rests.reduce((a, b) => a + b) / rests.length).round();
    final unit = st.unit;

    Widget stat(String label, String value, Key k) => Expanded(
      child: Column(
        children: [
          Text(
            value,
            key: k,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          Text(
            label,
            style: const TextStyle(color: AppTheme.textMedium, fontSize: 11),
          ),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(formatDate(s.startedAt, st.isJa)),
        actions: [
          IconButton(
            key: const Key('session_to_routine'),
            tooltip: t.tr('ルーティンにする', 'Make routine'),
            icon: const Icon(Icons.playlist_add),
            onPressed: s.exercises.isEmpty
                ? null
                : () => openRoutineFromSession(context, s),
          ),
          IconButton(
            key: const Key('delete_session'),
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _delete(context, t),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            decoration: AppTheme.cardDecoration(),
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                stat(
                  t.tr('合計時間', 'Total time'),
                  formatClock(s.duration()),
                  const Key('d_time'),
                ),
                stat(
                  t.tr('セット', 'Sets'),
                  '${s.totalSets}',
                  const Key('d_sets'),
                ),
                stat(
                  t.volume,
                  formatVolume(s.totalVolumeKg, unit),
                  const Key('d_vol'),
                ),
                stat(
                  t.tr('平均レスト', 'Avg rest'),
                  avgRest == null ? '-' : formatSeconds(avgRest),
                  const Key('d_rest'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (var ei = 0; ei < s.exercises.length; ei++)
            _ExerciseBlock(
              session: s,
              index: ei,
              name:
                  defs[s.exercises[ei].exerciseId]?.name(st.isJa) ??
                  s.exercises[ei].exerciseId,
              unit: unit,
              t: t,
              onEdit: (si) => _editSet(context, s, ei, si),
              onDelete: (si) => _deleteSet(context, s, ei, si),
            ),
        ],
      ),
    );
  }
}

class _ExerciseBlock extends StatelessWidget {
  const _ExerciseBlock({
    required this.session,
    required this.index,
    required this.name,
    required this.unit,
    required this.t,
    required this.onEdit,
    required this.onDelete,
  });

  final WorkoutSession session;
  final int index;
  final String name;
  final WeightUnit unit;
  final Strings t;
  final void Function(int) onEdit;
  final void Function(int) onDelete;

  @override
  Widget build(BuildContext context) {
    final ex = session.exercises[index];
    final best = ex.workingSets.isEmpty
        ? 0.0
        : ex.workingSets
              .map((x) => epley1RM(x.weightKg, x.reps))
              .reduce((a, b) => a > b ? a : b);
    var n = 0;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            if (best > 0)
              Text(
                'e1RM ${formatWeight(best, unit)} ${unit.label}',
                style: const TextStyle(
                  color: AppTheme.textMedium,
                  fontSize: 12,
                ),
              ),
            const SizedBox(height: 6),
            for (var si = 0; si < ex.sets.length; si++)
              Builder(
                builder: (_) {
                  final set = ex.sets[si];
                  if (!set.isWarmup) n++;
                  return InkWell(
                    key: Key('dset_${index}_$si'),
                    onTap: () => onEdit(si),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 28,
                            child: Text(
                              set.isWarmup ? t.warmupShort : '$n',
                              style: TextStyle(
                                color: set.isWarmup
                                    ? AppTheme.warningAmber
                                    : AppTheme.textMedium,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              formatSetLine(set.weightKg, set.reps, unit) +
                                  (set.rpe == null
                                      ? ''
                                      : '  @${set.rpe!.toStringAsFixed(set.rpe! % 1 == 0 ? 0 : 1)}'),
                            ),
                          ),
                          IconButton(
                            key: Key('ddel_${index}_$si'),
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(
                              Icons.close,
                              size: 18,
                              color: AppTheme.textLight,
                            ),
                            onPressed: () => onDelete(si),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
