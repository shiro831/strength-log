import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_database.dart';
import '../data/models/exercise_def.dart';
import '../data/models/taxonomy.dart';
import '../data/models/workout_session.dart';
import '../data/strength_calc.dart';
import '../l10n/format.dart';
import '../l10n/strings.dart';
import '../session/session_controller.dart';
import '../theme/app_theme.dart';
import 'compare_charts.dart';
import 'exercise_picker.dart';
import 'history_chart.dart';
import 'one_rm_badge.dart';
import 'dumbbell_picker.dart';
import 'plate_loader.dart';
import 'reps_picker.dart';
import 'section_label.dart';

class ActiveSessionScreen extends StatefulWidget {
  const ActiveSessionScreen({super.key});

  @override
  State<ActiveSessionScreen> createState() => _ActiveSessionScreenState();
}

class _ActiveSessionScreenState extends State<ActiveSessionScreen> {
  Timer? _ticker;
  int _exIndex = 0; // selected exercise (parent tab)
  final _tabScroll = ScrollController();
  final Map<int, GlobalKey> _tabKeys = {};

  void _selectExercise(int i) {
    setState(() => _exIndex = i);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _tabKeys[i]?.currentContext;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.5,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  void initState() {
    super.initState();
    // Re-render once a second so the clock and rest countdown advance. All
    // values are derived from timestamps, so a throttled tab never drifts.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _tabScroll.dispose();
    super.dispose();
  }

  Future<void> _addExercise() async {
    final c = context.read<SessionController>();
    final id = await showExercisePicker(context);
    if (id == null) return;
    await c.addExercise(id);
    if (!mounted) return;
    // Jump to the exercise that was just added (the last tab).
    final n = c.session?.exercises.length ?? 0;
    if (n > 0) _selectExercise(n - 1);
  }

  Future<void> _finish(Strings t) async {
    final c = context.read<SessionController>();
    final navigator = Navigator.of(context);
    final empty = (c.session?.totalSets ?? 0) == 0;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.finishTitle),
        content: empty ? Text(t.finishEmpty) : null,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t.keepGoing),
          ),
          TextButton(
            key: const Key('confirm_finish'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t.finish),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final done = await c.finish();
    if (!mounted) return;
    navigator.pop();
    if (done != null) {
      ScaffoldMessenger.of(navigator.context).showSnackBar(
        SnackBar(
          content: Text(
            '${t.workoutSaved} · ${t.minutesLabel(done.duration())}'
            '${c.recordCount > 0 ? ' · 🏆 ${c.recordCount}' : ''}',
          ),
          backgroundColor: AppTheme.successGreen,
        ),
      );
      c.clearRecords();
    }
  }

  Future<void> _discard(Strings t) async {
    final c = context.read<SessionController>();
    final navigator = Navigator.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.discardTitle),
        content: Text(t.discardBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t.cancel),
          ),
          TextButton(
            key: const Key('confirm_discard'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              t.discard,
              style: const TextStyle(color: AppTheme.errorRed),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await c.discard();
    if (mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<SessionController>();
    final db = context.watch<AppDatabase>();
    final t = Strings(db.settings.isJa);
    final s = c.session;

    if (s == null) {
      // Session ended elsewhere; nothing to show.
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(t.noHistory)),
      );
    }

    final defs = db.exerciseMap();
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: t.leaveAndKeep,
          icon: const Icon(Icons.keyboard_arrow_down),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          children: [
            Text(t.workout, style: const TextStyle(fontSize: 14)),
            Text(
              formatClock(c.elapsed()),
              key: const Key('session_clock'),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            key: const Key('session_menu'),
            onSelected: (v) {
              if (v == 'discard') _discard(t);
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'discard', child: Text(t.discard)),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton(
              key: const Key('finish_button'),
              onPressed: () => _finish(t),
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.successGreen,
              ),
              child: Text(t.finish),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (s.exercises.isEmpty)
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 48),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.fitness_center,
                          size: 48,
                          color: AppTheme.textLight,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          t.noExercisesYet,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppTheme.textMedium),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    key: const Key('add_exercise'),
                    onPressed: _addExercise,
                    icon: const Icon(Icons.add),
                    label: Text(t.addExercise),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            _ExerciseTabBar(
              names: [
                for (final e in s.exercises)
                  defs[e.exerciseId]?.name(db.settings.isJa) ?? e.exerciseId,
              ],
              selected: _exIndex.clamp(0, s.exercises.length - 1),
              controller: _tabScroll,
              keyFor: (i) => _tabKeys.putIfAbsent(i, GlobalKey.new),
              onSelect: _selectExercise,
              onAdd: _addExercise,
              addTooltip: t.addExercise,
            ),
            Expanded(
              // Every exercise page stays alive so a half-entered set is not
              // lost when switching tabs.
              child: IndexedStack(
                index: _exIndex.clamp(0, s.exercises.length - 1),
                children: [
                  for (var i = 0; i < s.exercises.length; i++)
                    _ExercisePage(
                      key: ValueKey('ex_${i}_${s.exercises[i].exerciseId}'),
                      index: i,
                      exercise: s.exercises[i],
                      def: defs[s.exercises[i].exerciseId],
                    ),
                ],
              ),
            ),
          ],
          if (c.restActive) _RestBar(t: t),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- rest bar

class _RestBar extends StatelessWidget {
  const _RestBar({required this.t});
  final Strings t;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<SessionController>();
    final remaining = c.restRemainingSec() ?? 0;
    final over = remaining <= 0;
    final total = c.restTotalSec == 0 ? 1 : c.restTotalSec;
    final progress = over ? 1.0 : 1 - (remaining / total).clamp(0.0, 1.0);
    final color = over ? AppTheme.successGreen : AppTheme.primary;

    return Material(
      elevation: 12,
      color: over ? const Color(0xFFE8F8F1) : Colors.white,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LinearProgressIndicator(
                value: progress,
                color: color,
                backgroundColor: color.withValues(alpha: 0.15),
                minHeight: 4,
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(over ? Icons.check_circle : Icons.timer, color: color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          over ? t.restOver : t.rest,
                          style: TextStyle(
                            fontSize: 12,
                            color: color,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          formatClock(Duration(seconds: remaining)),
                          key: const Key('rest_clock'),
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    key: const Key('rest_minus'),
                    onPressed: () => c.adjustRest(-15),
                    child: const Text('-15s'),
                  ),
                  TextButton(
                    key: const Key('rest_plus'),
                    onPressed: () => c.adjustRest(15),
                    child: const Text('+15s'),
                  ),
                  FilledButton.tonal(
                    key: const Key('rest_skip'),
                    onPressed: c.skipRest,
                    child: Text(t.skip),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------- exercise tab bar

/// Parent tabs: one per exercise, scrolls sideways. The "+" stays pinned.
class _ExerciseTabBar extends StatelessWidget {
  const _ExerciseTabBar({
    required this.names,
    required this.selected,
    required this.controller,
    required this.keyFor,
    required this.onSelect,
    required this.onAdd,
    required this.addTooltip,
  });

  final List<String> names;
  final int selected;
  final ScrollController controller;
  final GlobalKey Function(int) keyFor;
  final ValueChanged<int> onSelect;
  final VoidCallback onAdd;
  final String addTooltip;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 1,
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                key: const Key('exercise_tabs'),
                controller: controller,
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(
                  children: [
                    for (var i = 0; i < names.length; i++)
                      InkWell(
                        key: keyFor(i),
                        onTap: () => onSelect(i),
                        child: Container(
                          height: 48,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: i == selected
                                    ? AppTheme.primary
                                    : Colors.transparent,
                                width: 3,
                              ),
                            ),
                          ),
                          child: Text(
                            names[i],
                            key: Key('ex_tab_$i'),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: i == selected
                                  ? FontWeight.w800
                                  : FontWeight.w500,
                              color: i == selected
                                  ? AppTheme.primary
                                  : AppTheme.textMedium,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            IconButton(
              key: const Key('add_exercise'),
              tooltip: addTooltip,
              onPressed: onAdd,
              icon: const Icon(Icons.add_circle_outline),
              color: AppTheme.primary,
            ),
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------------------- exercise page

/// One exercise: child tabs "record" (enter the current set) and "list"
/// (every set done today + comparison charts).
class _ExercisePage extends StatefulWidget {
  const _ExercisePage({
    super.key,
    required this.index,
    required this.exercise,
    required this.def,
  });

  final int index;
  final SessionExercise exercise;
  final ExerciseDef? def;

  @override
  State<_ExercisePage> createState() => _ExercisePageState();
}

class _ExercisePageState extends State<_ExercisePage> {
  int _sub = 0;

  @override
  Widget build(BuildContext context) {
    final db = context.watch<AppDatabase>();
    final t = Strings(db.settings.isJa);
    final n = widget.exercise.sets.length;

    Widget pill(int i, String label, IconData icon, Key key) {
      final on = _sub == i;
      return Expanded(
        child: GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _sub = i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              boxShadow: on
                  ? [
                      BoxShadow(
                        color: AppTheme.primary.withValues(alpha: 0.18),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 17,
                  color: on ? AppTheme.primary : AppTheme.textMedium,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: on ? FontWeight.w800 : FontWeight.w500,
                    color: on ? AppTheme.primary : AppTheme.textMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: AppTheme.primarySoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                pill(
                  0,
                  t.tr('記録', 'Log'),
                  Icons.edit_note,
                  Key('sub_log_${widget.index}'),
                ),
                pill(
                  1,
                  n == 0
                      ? t.tr('本日の一覧', 'Today')
                      : t.tr('本日の一覧 ($n)', 'Today ($n)'),
                  Icons.show_chart,
                  Key('sub_list_${widget.index}'),
                ),
                pill(
                  2,
                  t.tr('過去の記録', 'History'),
                  Icons.timeline,
                  Key('sub_history_${widget.index}'),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _sub,
            children: [
              ListView(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
                children: [
                  _ExerciseCard(
                    index: widget.index,
                    exercise: widget.exercise,
                    def: widget.def,
                  ),
                ],
              ),
              _SetListTab(
                index: widget.index,
                exercise: widget.exercise,
                def: widget.def,
              ),
              _HistoryTab(exercise: widget.exercise),
            ],
          ),
        ),
      ],
    );
  }
}

/// Child tab 2: every set done today for this exercise, plus line charts that
/// compare today with last time and with the all-time best session.
class _SetListTab extends StatelessWidget {
  const _SetListTab({
    required this.index,
    required this.exercise,
    required this.def,
  });

  final int index;
  final SessionExercise exercise;
  final ExerciseDef? def;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<SessionController>();
    final db = context.watch<AppDatabase>();
    final t = Strings(db.settings.isJa);
    final unit = db.settings.unit;
    final working = exercise.workingSets;
    final volume = working.fold<double>(0, (a, e) => a + e.volume);
    final last = c.lastPerformance(exercise.exerciseId);
    final best = c.bestPerformance(exercise.exerciseId);
    final rm = c.oneRepMax(exercise.exerciseId, working);

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
      children: [
        Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        t.tr('今日のセット', "Today's sets"),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (working.isNotEmpty)
                      Text(
                        (def?.isBodyweight ?? false) && volume == 0
                            ? formatSetsSummary(
                                sets: working.length,
                                reps: working.fold<int>(
                                  0,
                                  (a, e) => a + e.reps,
                                ),
                                volumeKg: 0,
                                unit: unit,
                                ja: t.ja,
                                allBodyweight: true,
                              )
                            : '${working.length} ${t.sets} · '
                                  '${formatWeight(volume, unit)} ${unit.label}',
                        key: Key('list_summary_$index'),
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textMedium,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                if ((def?.isBodyweight ?? false) &&
                    !working.any((w) => w.weightKg != 0))
                  BestRepsBadge(
                    key: Key('best_reps_today_$index'),
                    t: t,
                    today: working.fold<int>(
                      0,
                      (m, w) => w.reps > m ? w.reps : m,
                    ),
                    best: c.bestBodyweightReps(exercise.exerciseId),
                  )
                else
                  OneRepMaxBadge(
                    key: Key('one_rm_today_$index'),
                    rm: rm,
                    unit: unit,
                    t: t,
                    bodyweight: def?.isBodyweight ?? false,
                  ),
                const SizedBox(height: 6),
                if (exercise.sets.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Text(
                      t.tr(
                        'まだ記録がありません。「記録」タブでセットを記録しましょう。',
                        'Nothing logged yet. Log a set in the Log tab.',
                      ),
                      key: Key('list_empty_$index'),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textMedium,
                      ),
                    ),
                  ),
                for (var i = 0; i < exercise.sets.length; i++)
                  _LoggedSetRow(
                    exerciseIndex: index,
                    setIndex: i,
                    set: exercise.sets[i],
                    number: _workingNumberOf(exercise, i),
                    unit: unit,
                    t: t,
                    bodyweight: def?.isBodyweight ?? false,
                  ),
              ],
            ),
          ),
        ),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: SetComparisonCharts(
              repsOnly:
                  (def?.isBodyweight ?? false) &&
                  !working.any((w) => w.weightKg != 0) &&
                  !(last?.sets.any((w) => w.weightKg != 0) ?? false),
              today: working,
              last: last,
              best: best,
              unit: unit,
              t: t,
            ),
          ),
        ),
      ],
    );
  }
}

/// Child tab 3: how this exercise developed over the past sessions.
class _HistoryTab extends StatelessWidget {
  const _HistoryTab({required this.exercise});

  final SessionExercise exercise;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<SessionController>();
    final db = context.watch<AppDatabase>();
    final t = Strings(db.settings.isJa);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: SetHistoryChart(
              past: c.performances(exercise.exerciseId),
              today: exercise.workingSets,
              unit: db.settings.unit,
              t: t,
            ),
          ),
        ),
      ],
    );
  }
}

/// Display number: warm-ups show "W", working sets count 1, 2, 3...
int _workingNumberOf(SessionExercise ex, int index) {
  var n = 0;
  for (var i = 0; i <= index; i++) {
    if (!ex.sets[i].isWarmup) n++;
  }
  return n;
}

// ------------------------------------------------------------ exercise card

class _ExerciseCard extends StatefulWidget {
  const _ExerciseCard({
    required this.index,
    required this.exercise,
    required this.def,
  });

  final int index;
  final SessionExercise exercise;
  final ExerciseDef? def;

  @override
  State<_ExerciseCard> createState() => _ExerciseCardState();
}

class _ExerciseCardState extends State<_ExerciseCard> {
  double _weightKg = 0;
  int _reps = 8;
  double? _rpe;
  bool _warmup = false;
  bool _seeded = false;
  int _lastSetCount = -1;

  void _seed(SessionController c) {
    final n = widget.exercise.sets.length;
    // Re-seed when the set count changes (a set was logged/deleted) so the
    // next row is pre-filled from what the lifter just did.
    if (_seeded && n == _lastSetCount) return;
    final s = c.suggestNext(widget.index);
    _weightKg = s.weightKg;
    _reps = s.reps;
    _rpe = null;
    _seeded = true;
    _lastSetCount = n;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<SessionController>();
    final db = context.watch<AppDatabase>();
    final settings = db.settings;
    final t = Strings(settings.isJa);
    final unit = settings.unit;
    final def = widget.def;
    final ja = settings.isJa;
    _seed(c);

    final isBw = def?.isBodyweight ?? false;
    final isBarbell = def?.equipment == Equipment.barbell;
    final isDumbbell = def?.equipment == Equipment.dumbbell && !isBw;
    final step = unit == WeightUnit.kg ? 2.5 : 5.0; // display units
    final weightNudge = _WeightNudge(
      compact: isBarbell,
      keyPrefix: 'w_${widget.index}',
      label: '${t.weight} (${unit.label})',
      stepText: '${formatWeight(displayToKg(step, unit), unit)} ${unit.label}',
      onMinus: () => setState(() {
        final v = kgToDisplay(_weightKg, unit) - step;
        _weightKg = displayToKg(isBw ? v : (v < 0 ? 0 : v), unit);
      }),
      onPlus: () => setState(() {
        _weightKg = displayToKg(kgToDisplay(_weightKg, unit) + step, unit);
      }),
    );

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    def?.name(ja) ?? widget.exercise.exerciseId,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (def != null)
                  Text(
                    '${t.muscle(def.primary)} · ${t.equip(def.equipment)}',
                    key: Key('ex_meta_${widget.index}'),
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      color: AppTheme.textMedium,
                      fontSize: 12,
                    ),
                  ),
                PopupMenuButton<String>(
                  key: Key('ex_menu_${widget.index}'),
                  onSelected: (v) {
                    if (v == 'remove') c.removeExercise(widget.index);
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'remove',
                      child: Text(t.removeExercise),
                    ),
                  ],
                ),
              ],
            ),
            const Divider(height: 16),
            if (isBw)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  t.bodyweightHint,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.textMedium,
                  ),
                ),
              ),
            _SetBanner(
              index: widget.index,
              title: _warmup
                  ? t.warmup
                  : () {
                      final n = widget.exercise.workingSets.length + 1;
                      final tg = c.targetFor(widget.exercise.exerciseId);
                      return tg == null
                          ? t.tr('$nセット目', 'Set $n')
                          : t.tr(
                              '$nセット目(目標${tg.targetSets}セット)',
                              'Set $n (target ${tg.targetSets} sets)',
                            );
                    }(),
              target: _warmup ? null : _targetText(c, t, unit, isBw),
              weightText: isBw
                  ? formatBodyweight(_weightKg, unit)
                  : formatWeight(_weightKg, unit),
              unitLabel: isBw ? '' : unit.label,
              repsFirst: isBw && _weightKg == 0,
              compare: _warmup ? null : _compareText(c, t),
              reps: _reps,
              repsLabel: t.tr('レップ', 'reps'),
              leading: isDumbbell
                  ? DumbbellIcon(
                      key: Key('db_icon_${widget.index}'),
                      kg: _weightKg,
                      scale: 0.8,
                      onDark: true,
                    )
                  : null,
              onTapWeight: () async {
                final v = await _askNumber(
                  context,
                  t.weight,
                  formatWeight(_weightKg, unit),
                  allowNegative: isBw,
                  decimal: true,
                );
                if (v != null) setState(() => _weightKg = displayToKg(v, unit));
              },
              onTapReps: () async {
                final v = await _askNumber(
                  context,
                  t.reps,
                  '$_reps',
                  allowNegative: false,
                  decimal: false,
                );
                if (v != null && v >= 1) setState(() => _reps = v.round());
              },
            ),
            const SizedBox(height: 8),
            Builder(
              builder: (context) {
                // Live: includes the set being entered right now.
                final logged = StrengthCalc.bestEstimate(
                  widget.exercise.workingSets,
                );
                final pending = _warmup ? 0.0 : epley1RM(_weightKg, _reps);
                final live = pending > logged ? pending : logged;
                final plainBw =
                    isBw &&
                    _weightKg == 0 &&
                    !widget.exercise.workingSets.any((w) => w.weightKg != 0);
                if (plainBw) {
                  var todayBest = 0;
                  for (final w in widget.exercise.workingSets) {
                    if (w.reps > todayBest) todayBest = w.reps;
                  }
                  if (!_warmup && _reps > todayBest) todayBest = _reps;
                  return BestRepsBadge(
                    key: Key('best_reps_log_${widget.index}'),
                    t: t,
                    today: todayBest,
                    best: c.bestBodyweightReps(widget.exercise.exerciseId),
                    compact: true,
                  );
                }
                return OneRepMaxBadge(
                  key: Key('one_rm_log_${widget.index}'),
                  rm: OneRepMax(estimatedKg: live),
                  unit: unit,
                  t: t,
                  label: t.tr('今日の推定1RM', "Today's est. 1RM"),
                  estimateNote: t.tr(
                    '今日のセット+入力中の値から計算',
                    "From today's sets + the set being entered",
                  ),
                  liveUpdated: logged > 0 && pending > logged + 0.0001,
                  compact: true,
                  bodyweight: isBw,
                );
              },
            ),
            const SizedBox(height: 10),
            if (isDumbbell)
              DumbbellPicker(
                index: widget.index,
                weightKg: _weightKg,
                unit: unit,
                t: t,
                onWeightChanged: (kg) => setState(() => _weightKg = kg),
              )
            else if (isBarbell)
              PlateLoader(
                index: widget.index,
                weightKg: _weightKg,
                barKg: settings.barKg,
                unit: unit,
                t: t,
                weightRow: weightNudge,
                onWeightChanged: (kg) => setState(() => _weightKg = kg),
                onBarChanged: (kg) =>
                    db.saveSettings(settings.copyWith(barKg: kg)),
              )
            else
              weightNudge,
            const SizedBox(height: 8),
            RepsPicker(
              index: widget.index,
              reps: _reps,
              t: t,
              onChanged: (n) => setState(() => _reps = n),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                SectionLabel(t.rpe),
                const SizedBox(width: 8),
                for (final v in const [7.0, 7.5, 8.0, 8.5, 9.0, 9.5, 10.0])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: ChoiceChip(
                        key: Key('rpe_${widget.index}_$v'),
                        label: SizedBox(
                          width: double.infinity,
                          child: Text(
                            v == v.roundToDouble()
                                ? v.toStringAsFixed(0)
                                : v.toString(),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        showCheckmark: false,
                        labelPadding: EdgeInsets.zero,
                        padding: EdgeInsets.zero,
                        selected: _rpe == v,
                        visualDensity: VisualDensity.compact,
                        onSelected: (sel) =>
                            setState(() => _rpe = sel ? v : null),
                      ),
                    ),
                  ),
              ],
            ),
            Row(
              children: [
                Checkbox(
                  key: Key('warmup_${widget.index}'),
                  value: _warmup,
                  onChanged: (v) => setState(() => _warmup = v ?? false),
                ),
                Text(t.warmup, style: const TextStyle(fontSize: 13)),
              ],
            ),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: Key('log_set_${widget.index}'),
                onPressed: () => _log(c, t),
                icon: const Icon(Icons.check),
                label: Text(t.logSet),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// "目標 67.5 kg × 8-12 回": weight from the same set number last time,
  /// reps from the routine target (or last time). Null when nothing is known.
  /// Reps of the matching set last time vs the set being entered now.
  String? _compareText(SessionController c, Strings t) {
    final last = c.lastPerformance(widget.exercise.exerciseId);
    if (last == null || last.sets.isEmpty) return null;
    final n = widget.exercise.workingSets.length;
    final ref = last.sets[n.clamp(0, last.sets.length - 1)];
    return formatRepsDelta(lastReps: ref.reps, nowReps: _reps, ja: t.ja);
  }

  String? _targetText(
    SessionController c,
    Strings t,
    WeightUnit unit,
    bool bw,
  ) {
    final id = widget.exercise.exerciseId;
    final tg = c.targetFor(id);
    final last = c.lastPerformance(id);
    SetEntry? ref;
    if (last != null && last.sets.isNotEmpty) {
      final n = widget.exercise.workingSets.length;
      ref = last.sets[n.clamp(0, last.sets.length - 1)];
    }
    if (ref == null && tg == null) return null;
    final reps = tg != null
        ? (tg.repsMin == tg.repsMax
              ? '${tg.repsMin}'
              : '${tg.repsMin}-${tg.repsMax}')
        : '${ref!.reps}';
    final repsLabel = t.tr('レップ', 'reps');
    if (ref == null) return '${t.tr('目標', 'Target')} $reps $repsLabel';
    final w = bw
        ? formatBodyweight(ref.weightKg, unit)
        : '${formatWeight(ref.weightKg, unit)} ${unit.label}';
    return '${t.tr('目標', 'Target')} $w × $reps $repsLabel';
  }

  Future<void> _log(SessionController c, Strings t) async {
    final messenger = ScaffoldMessenger.of(context);
    final res = await c.logSet(
      widget.index,
      weightKg: _weightKg,
      reps: _reps,
      rpe: _rpe,
      isWarmup: _warmup,
    );
    if (res == null || !mounted) return;
    setState(() {
      _warmup = false;
      _rpe = null;
    });
    if (res.records.isNotEmpty) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text('🏆 ${t.newRecord}'),
            backgroundColor: AppTheme.warningAmber,
            duration: const Duration(seconds: 2),
          ),
        );
    }
  }
}

class _LoggedSetRow extends StatelessWidget {
  const _LoggedSetRow({
    required this.exerciseIndex,
    required this.setIndex,
    required this.set,
    required this.number,
    required this.unit,
    required this.t,
    this.bodyweight = false,
  });

  final int exerciseIndex;
  final int setIndex;
  final SetEntry set;
  final int number;
  final WeightUnit unit;
  final Strings t;
  final bool bodyweight;

  @override
  Widget build(BuildContext context) {
    final c = context.read<SessionController>();
    return InkWell(
      key: Key('edit_set_${exerciseIndex}_$setIndex'),
      borderRadius: BorderRadius.circular(10),
      onTap: () => showDialog<void>(
        context: context,
        builder: (_) => _EditSetDialog(
          exerciseIndex: exerciseIndex,
          setIndex: setIndex,
          set: set,
          number: number,
          unit: unit,
          t: t,
          controller: c,
          bodyweight: bodyweight,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: set.isWarmup
                    ? AppTheme.warningAmber.withValues(alpha: 0.2)
                    : AppTheme.primary.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Text(
                set.isWarmup ? t.warmupShort : '$number',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '${formatSetLine(set.weightKg, set.reps, unit, bodyweight: bodyweight, ja: t.ja)}'
                '${set.rpe != null ? '   @${set.rpe}' : ''}',
                key: Key('set_${exerciseIndex}_$setIndex'),
                style: const TextStyle(fontSize: 16),
              ),
            ),
            IconButton(
              key: Key('del_set_${exerciseIndex}_$setIndex'),
              tooltip: t.deleteSet,
              icon: const Icon(Icons.close, size: 18),
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints.tightFor(width: 44, height: 30),
              onPressed: () => c.deleteSet(exerciseIndex, setIndex),
            ),
          ],
        ),
      ),
    );
  }
}

/// Edit a logged set (weight, reps, RPE, warm-up flag) or delete it.
class _EditSetDialog extends StatefulWidget {
  const _EditSetDialog({
    required this.exerciseIndex,
    required this.setIndex,
    required this.set,
    required this.number,
    required this.unit,
    required this.t,
    required this.controller,
    this.bodyweight = false,
  });

  final bool bodyweight;

  final int exerciseIndex;
  final int setIndex;
  final SetEntry set;
  final int number;
  final WeightUnit unit;
  final Strings t;
  final SessionController controller;

  @override
  State<_EditSetDialog> createState() => _EditSetDialogState();
}

class _EditSetDialogState extends State<_EditSetDialog> {
  late final TextEditingController _w;
  late int _reps;
  late double? _rpe;
  late bool _warmup;

  @override
  void initState() {
    super.initState();
    _w = TextEditingController(
      text: formatWeight(widget.set.weightKg, widget.unit),
    );
    _reps = widget.set.reps;
    _rpe = widget.set.rpe;
    _warmup = widget.set.isWarmup;
  }

  @override
  void dispose() {
    _w.dispose();
    super.dispose();
  }

  double? get _weightKg {
    final v = double.tryParse(_w.text.trim().replaceAll(',', '.'));
    return v == null ? null : displayToKg(v, widget.unit);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final title = _warmup
        ? t.tr('ウォームアップを編集', 'Edit warm-up set')
        : t.tr('${widget.number}セット目を編集', 'Edit set ${widget.number}');
    return AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('edit_weight'),
              controller: _w,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: InputDecoration(
                labelText: widget.bodyweight
                    ? t.tr(
                        '追加重量 (${widget.unit.label}) ・ 0=BW、マイナス=補助',
                        'Added (${widget.unit.label}) - 0 = BW, minus = assisted',
                      )
                    : '${t.weight} (${widget.unit.label})',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Text(t.reps),
                const Spacer(),
                IconButton.filledTonal(
                  key: const Key('edit_reps_minus'),
                  onPressed: _reps > 1 ? () => setState(() => _reps--) : null,
                  icon: const Icon(Icons.remove),
                ),
                SizedBox(
                  width: 44,
                  child: Text(
                    '$_reps',
                    key: const Key('edit_reps'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton.filledTonal(
                  key: const Key('edit_reps_plus'),
                  onPressed: () => setState(() => _reps++),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              t.rpe,
              style: const TextStyle(fontSize: 12, color: AppTheme.textMedium),
            ),
            Wrap(
              spacing: 4,
              children: [
                for (final v in const [7.0, 7.5, 8.0, 8.5, 9.0, 9.5, 10.0])
                  ChoiceChip(
                    key: Key('edit_rpe_$v'),
                    label: Text(
                      v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v',
                    ),
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    selected: _rpe == v,
                    onSelected: (sel) => setState(() => _rpe = sel ? v : null),
                  ),
              ],
            ),
            CheckboxListTile(
              key: const Key('edit_warmup'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              value: _warmup,
              title: Text(t.warmup),
              onChanged: (v) => setState(() => _warmup = v ?? false),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('edit_delete'),
          onPressed: () {
            widget.controller.deleteSet(widget.exerciseIndex, widget.setIndex);
            Navigator.pop(context);
          },
          child: Text(
            t.tr('削除', 'Delete'),
            style: const TextStyle(color: AppTheme.errorRed),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.cancel),
        ),
        FilledButton(
          key: const Key('edit_save'),
          onPressed: () {
            final kg = _weightKg;
            if (kg == null) return;
            widget.controller.updateSet(
              widget.exerciseIndex,
              widget.setIndex,
              widget.set.copyWith(
                weightKg: kg,
                reps: _reps,
                rpe: _rpe,
                clearRpe: _rpe == null,
                isWarmup: _warmup,
              ),
            );
            Navigator.pop(context);
          },
          child: Text(t.save),
        ),
      ],
    );
  }
}

/// -/+ for the weight; the value itself is shown in the banner above.
class _WeightNudge extends StatelessWidget {
  const _WeightNudge({
    required this.keyPrefix,
    required this.label,
    required this.stepText,
    required this.onMinus,
    required this.onPlus,
    this.compact = false,
  });

  final bool compact;
  final String keyPrefix;
  final String label;
  final String stepText;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      // No label: just  [-]  2.5 kg  [+]  so it fits beside the plate buttons.
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton.filledTonal(
            key: Key('${keyPrefix}_minus'),
            onPressed: onMinus,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.remove),
          ),
          SizedBox(
            width: 58,
            child: Text(
              stepText,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: AppTheme.textMedium),
            ),
          ),
          IconButton.filledTonal(
            key: Key('${keyPrefix}_plus'),
            onPressed: onPlus,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add),
          ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: AppTheme.textMedium),
          ),
        ),
        IconButton.filledTonal(
          key: Key('${keyPrefix}_minus'),
          onPressed: onMinus,
          icon: const Icon(Icons.remove),
        ),
        SizedBox(
          width: 72,
          child: Text(
            stepText,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: AppTheme.textMedium),
          ),
        ),
        IconButton.filledTonal(
          key: Key('${keyPrefix}_plus'),
          onPressed: onPlus,
          icon: const Icon(Icons.add),
        ),
      ],
    );
  }
}

/// The set being entered, in one highlighted line: "60 kg × 8 回".
class _SetBanner extends StatelessWidget {
  const _SetBanner({
    required this.index,
    required this.title,
    this.target,
    required this.weightText,
    required this.unitLabel,
    required this.reps,
    required this.repsLabel,
    required this.onTapWeight,
    required this.onTapReps,
    this.leading,
    this.repsFirst = false,
    this.compare,
  });

  /// Plain bodyweight: show the reps as the big number and the load as a
  /// small caption (never a big "0").
  final bool repsFirst;

  /// "Last 18 -> now 20 (+2)" line under the numbers.
  final String? compare;
  final int index;
  final String title;
  final String? target;
  final String weightText;
  final String unitLabel;
  final int reps;
  final String repsLabel;
  final Widget? leading;
  final VoidCallback onTapWeight;
  final VoidCallback onTapReps;

  @override
  Widget build(BuildContext context) {
    const white = Colors.white;
    TextStyle big() => const TextStyle(
      fontSize: 34,
      fontWeight: FontWeight.w800,
      color: white,
      height: 1.1,
    );
    TextStyle small() => const TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      color: Color(0xCCFFFFFF),
    );

    return Container(
      key: Key('set_banner_$index'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: AppTheme.primaryGradient,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withValues(alpha: 0.28),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                title,
                key: Key('set_title_$index'),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xE6FFFFFF),
                ),
              ),
              const Spacer(),
              if (target != null)
                Text(
                  target!,
                  key: Key('set_target_$index'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xCCFFFFFF),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 2),
          if (repsFirst)
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          InkWell(
                            key: Key('r_${index}_value'),
                            onTap: onTapReps,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  '$reps',
                                  style: big().copyWith(fontSize: 44),
                                ),
                                const SizedBox(width: 4),
                                Text(repsLabel, style: small()),
                              ],
                            ),
                          ),
                          const SizedBox(width: 14),
                          InkWell(
                            key: Key('w_${index}_value'),
                            onTap: onTapWeight,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0x33FFFFFF),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                weightText,
                                style: small().copyWith(color: white),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: 10)],
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        InkWell(
                          key: Key('w_${index}_value'),
                          onTap: onTapWeight,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(weightText, style: big()),
                              if (unitLabel.isNotEmpty) ...[
                                const SizedBox(width: 4),
                                Text(unitLabel, style: small()),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          '×',
                          style: big().copyWith(fontWeight: FontWeight.w400),
                        ),
                        const SizedBox(width: 12),
                        InkWell(
                          key: Key('r_${index}_value'),
                          onTap: onTapReps,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text('$reps', style: big()),
                              const SizedBox(width: 4),
                              Text(repsLabel, style: small()),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          if (compare != null) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                compare!,
                key: Key('set_compare_$index'),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xE6FFFFFF),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

Future<double?> _askNumber(
  BuildContext context,
  String title,
  String initial, {
  required bool allowNegative,
  required bool decimal,
}) {
  final controller = TextEditingController(text: initial);
  return showDialog<double>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        key: const Key('number_input'),
        controller: controller,
        autofocus: true,
        keyboardType: TextInputType.numberWithOptions(
          decimal: decimal,
          signed: allowNegative,
        ),
        onSubmitted: (v) => Navigator.pop(ctx, double.tryParse(v)),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('×')),
        TextButton(
          key: const Key('number_ok'),
          onPressed: () {
            final v = double.tryParse(controller.text.trim());
            if (v == null || (!allowNegative && v < 0)) {
              Navigator.pop(ctx);
            } else {
              Navigator.pop(ctx, v);
            }
          },
          child: const Text('OK'),
        ),
      ],
    ),
  );
}
