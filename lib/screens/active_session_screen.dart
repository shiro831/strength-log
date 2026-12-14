import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_database.dart';
import '../data/models/exercise_def.dart';
import '../data/models/taxonomy.dart';
import '../data/models/workout_session.dart';
import '../l10n/strings.dart';
import '../session/session_controller.dart';
import '../theme/app_theme.dart';
import 'exercise_picker.dart';
import 'dumbbell_picker.dart';
import 'plate_loader.dart';
import 'reps_picker.dart';

class ActiveSessionScreen extends StatefulWidget {
  const ActiveSessionScreen({super.key});

  @override
  State<ActiveSessionScreen> createState() => _ActiveSessionScreenState();
}

class _ActiveSessionScreenState extends State<ActiveSessionScreen> {
  Timer? _ticker;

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
    super.dispose();
  }

  Future<void> _addExercise() async {
    final c = context.read<SessionController>();
    final id = await showExercisePicker(context);
    if (id != null) await c.addExercise(id);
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
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
              children: [
                if (s.exercises.isEmpty)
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
                for (var i = 0; i < s.exercises.length; i++)
                  _ExerciseCard(
                    key: ValueKey('ex_${i}_${s.exercises[i].exerciseId}'),
                    index: i,
                    exercise: s.exercises[i],
                    def: defs[s.exercises[i].exerciseId],
                  ),
                const SizedBox(height: 8),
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
          ),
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

// ------------------------------------------------------------ exercise card

class _ExerciseCard extends StatefulWidget {
  const _ExerciseCard({
    super.key,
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

    final last = c.lastPerformance(widget.exercise.exerciseId);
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
            if (def != null)
              Text(
                '${t.muscle(def.primary)} · ${t.equip(def.equipment)}',
                style: const TextStyle(
                  color: AppTheme.textMedium,
                  fontSize: 12,
                ),
              ),
            if (c.targetFor(widget.exercise.exerciseId) case final tg?)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '${t.tr('目標', 'Target')}: ${tg.targetSets}×${tg.repsMin}-${tg.repsMax}'
                  '  (${widget.exercise.workingSets.length}/${tg.targetSets})',
                  key: Key('target_${widget.index}'),
                  style: const TextStyle(
                    color: AppTheme.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            const SizedBox(height: 4),
            Text(
              last == null
                  ? t.noHistory
                  : '${t.lastTime}: ${last.sets.map((s) => '${formatWeight(s.weightKg, unit)}×${s.reps}').join('  ')}',
              key: Key('last_hint_${widget.index}'),
              style: const TextStyle(color: AppTheme.textMedium, fontSize: 12),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < widget.exercise.sets.length; i++)
              _LoggedSetRow(
                exerciseIndex: widget.index,
                setIndex: i,
                set: widget.exercise.sets[i],
                number: _workingNumber(i),
                unit: unit,
                t: t,
              ),
            const Divider(height: 24),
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
              weightText: isBw && _weightKg == 0
                  ? t.tr('自重', 'BW')
                  : formatWeight(_weightKg, unit),
              unitLabel: isBw && _weightKg == 0 ? '' : unit.label,
              reps: _reps,
              repsLabel: t.tr('回', 'reps'),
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
            const SizedBox(height: 12),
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
                Text(
                  '${t.rpe}  ',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textMedium,
                  ),
                ),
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

  /// Display number: warm-ups show "W", working sets count 1, 2, 3...
  int _workingNumber(int index) {
    var n = 0;
    for (var i = 0; i <= index; i++) {
      if (!widget.exercise.sets[i].isWarmup) n++;
    }
    return n;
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
  });

  final int exerciseIndex;
  final int setIndex;
  final SetEntry set;
  final int number;
  final WeightUnit unit;
  final Strings t;

  @override
  Widget build(BuildContext context) {
    final c = context.read<SessionController>();
    return Padding(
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
              '${formatWeight(set.weightKg, unit)} ${unit.label} × ${set.reps}'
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
    required this.weightText,
    required this.unitLabel,
    required this.reps,
    required this.repsLabel,
    required this.onTapWeight,
    required this.onTapReps,
    this.leading,
  });

  final int index;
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
      child: Row(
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
                  Text('×', style: big().copyWith(fontWeight: FontWeight.w400)),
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
