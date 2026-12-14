import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_database.dart';
import '../data/models/exercise_def.dart';
import '../data/models/routine.dart';
import '../data/models/taxonomy.dart';
import '../data/strength_calc.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';
import 'equipment_icon.dart';
import 'pill_chip.dart';
import 'exercise_form.dart';

/// Every exercise (built-in and custom) with equipment icons, search and
/// filters. Custom exercises can be added, edited and deleted here.
class ExerciseListScreen extends StatefulWidget {
  const ExerciseListScreen({super.key});

  @override
  State<ExerciseListScreen> createState() => _ExerciseListScreenState();
}

class _ExerciseListScreenState extends State<ExerciseListScreen> {
  String _query = '';
  Muscle? _muscle;
  Equipment? _equipment;
  bool _customOnly = false;

  Future<void> _add(Strings t) async {
    final db = context.read<AppDatabase>();
    final created = await showExerciseForm(context, t: t);
    if (created == null) return;
    await db.saveCustomExercise(created);
  }

  @override
  Widget build(BuildContext context) {
    final db = context.watch<AppDatabase>();
    final ja = db.settings.isJa;
    final t = Strings(ja);
    final all = db.exerciseMap().values.toList()
      ..sort((a, b) {
        final m = a.primary.index.compareTo(b.primary.index);
        return m != 0 ? m : a.name(ja).compareTo(b.name(ja));
      });
    final list = all
        .where((e) => _muscle == null || e.primary == _muscle)
        .where((e) => _equipment == null || e.equipment == _equipment)
        .where((e) => !_customOnly || e.isCustom)
        .where((e) => e.matches(_query))
        .toList();

    final rows = <Widget>[];
    Muscle? last;
    for (final e in list) {
      if (e.primary != last) {
        last = e.primary;
        final n = list.where((x) => x.primary == e.primary).length;
        rows.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Text(
              '${t.muscle(e.primary)}  $n',
              style: const TextStyle(
                color: AppTheme.textMedium,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
        );
      }
      rows.add(_row(context, db, e, t));
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(t.tr('種目一覧 (${all.length})', 'Exercises (${all.length})')),
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add_exercise'),
        backgroundColor: AppTheme.primary,
        foregroundColor: Colors.white,
        onPressed: () => _add(t),
        icon: const Icon(Icons.add),
        label: Text(t.tr('種目を追加', 'Add exercise')),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              key: const Key('exlist_search'),
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: t.search,
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          SizedBox(
            height: 50,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              children: [
                _chip(
                  t.all,
                  _equipment == null && !_customOnly,
                  () => setState(() {
                    _equipment = null;
                    _customOnly = false;
                  }),
                  key: const Key('eq_all'),
                ),
                for (final e in Equipment.values)
                  _chip(
                    t.equip(e),
                    _equipment == e,
                    () => setState(() {
                      _equipment = _equipment == e ? null : e;
                      _customOnly = false;
                    }),
                    key: Key('eq_${e.id}'),
                    icon: EquipmentIcon(e, size: 22),
                  ),
                _chip(
                  t.tr('自作', 'Custom'),
                  _customOnly,
                  () => setState(() {
                    _customOnly = !_customOnly;
                    if (_customOnly) _equipment = null;
                  }),
                  key: const Key('eq_custom'),
                  icon: const Icon(Icons.star, size: 18),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                _chip(
                  t.all,
                  _muscle == null,
                  () => setState(() => _muscle = null),
                  key: const Key('mu_all'),
                ),
                for (final m in Muscle.values)
                  _chip(
                    t.muscle(m),
                    _muscle == m,
                    () => setState(() => _muscle = _muscle == m ? null : m),
                    key: Key('mu_${m.id}'),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: list.isEmpty
                ? Center(
                    child: Text(
                      t.noMatches,
                      style: const TextStyle(color: AppTheme.textMedium),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.only(bottom: 96),
                    children: rows,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _chip(
    String label,
    bool selected,
    VoidCallback onTap, {
    Key? key,
    Widget? icon,
  }) => KeyedSubtree(
    key: key,
    child: PillChip(label: label, selected: selected, onTap: onTap, icon: icon),
  );

  Widget _row(BuildContext context, AppDatabase db, ExerciseDef e, Strings t) {
    final ja = t.ja;
    return ListTile(
      key: Key('exrow_${e.id}'),
      leading: EquipmentIcon(e.equipment, size: 42),
      title: Text(e.name(ja)),
      subtitle: Text(
        '${t.muscle(e.primary)} · ${t.equip(e.equipment)}'
        '${e.isCustom ? ' · ★' : ''}',
      ),
      trailing: Text(
        formatClock(Duration(seconds: e.defaultRestSec)),
        style: const TextStyle(color: AppTheme.textLight, fontSize: 12),
      ),
      onTap: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => ExerciseDetailSheet(exerciseId: e.id),
      ),
    );
  }
}

/// Detail of one exercise: muscles, equipment, usage, best 1RM, rest, and
/// edit / delete for custom exercises.
class ExerciseDetailSheet extends StatelessWidget {
  const ExerciseDetailSheet({super.key, required this.exerciseId});
  final String exerciseId;

  Future<void> _edit(BuildContext context, AppDatabase db, Strings t) async {
    final e = db.exerciseMap()[exerciseId];
    if (e == null) return;
    final edited = await showExerciseForm(context, t: t, initial: e);
    if (edited == null) return;
    await db.saveCustomExercise(edited);
    // A remembered rest override would otherwise shadow the edited value.
    if (db.hasRestOverride(exerciseId)) {
      await db.setRestOverride(exerciseId, edited.defaultRestSec);
    }
  }

  Future<void> _delete(BuildContext context, AppDatabase db, Strings t) async {
    final usage = db.exerciseUsage(exerciseId);
    final nav = Navigator.of(context);
    if (usage.sessions > 0) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(t.tr('削除できません', 'Cannot delete')),
          content: Text(
            t.tr(
              'この種目は${usage.sessions}回のトレーニング記録で使われています。記録を守るため、削除はできません。',
              'This exercise is used in ${usage.sessions} workout(s). To protect your history it cannot be deleted.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.tr('この種目を削除しますか?', 'Delete this exercise?')),
        content: usage.routines > 0
            ? Text(
                t.tr(
                  '${usage.routines}件のルーティンからも外れます。',
                  'It will also be removed from ${usage.routines} routine(s).',
                ),
              )
            : null,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t.cancel),
          ),
          TextButton(
            key: const Key('confirm_delete_exercise'),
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
    for (final r in db.allRoutines()) {
      if (r.items.any((i) => i.exerciseId == exerciseId)) {
        await db.saveRoutine(
          Routine(
            id: r.id,
            name: r.name,
            updatedAt: DateTime.now(),
            items: r.items.where((i) => i.exerciseId != exerciseId).toList(),
          ),
        );
      }
    }
    await db.deleteCustomExercise(exerciseId);
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final db = context.watch<AppDatabase>();
    final ja = db.settings.isJa;
    final t = Strings(ja);
    final unit = db.settings.unit;
    final e = db.exerciseMap()[exerciseId];
    if (e == null) return const SizedBox(height: 120);
    final used = db
        .finishedSessions()
        .where((s) => s.exercises.any((x) => x.exerciseId == e.id))
        .toList();
    var best = 0.0;
    for (final s in used) {
      for (final x in s.exercises.where((x) => x.exerciseId == e.id)) {
        final v = StrengthCalc.bestEstimate(x.sets);
        if (v > best) best = v;
      }
    }
    final rest = e.defaultRestSec;

    Widget stat(String label, String value, Key k) => Expanded(
      child: Column(
        children: [
          Text(
            value,
            key: k,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          Text(
            label,
            style: const TextStyle(color: AppTheme.textMedium, fontSize: 11),
          ),
        ],
      ),
    );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                EquipmentIcon(e.equipment, size: 56),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.name(ja),
                        key: const Key('detail_name'),
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (e.name(!ja) != e.name(ja))
                        Text(
                          e.name(!ja),
                          style: const TextStyle(
                            color: AppTheme.textMedium,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                Chip(
                  label: Text(t.equip(e.equipment)),
                  visualDensity: VisualDensity.compact,
                ),
                Chip(
                  label: Text('${t.tr('主', 'Main')}: ${t.muscle(e.primary)}'),
                  visualDensity: VisualDensity.compact,
                ),
                for (final m in e.secondary)
                  Chip(
                    label: Text(t.muscle(m)),
                    visualDensity: VisualDensity.compact,
                  ),
                if (e.isCustom)
                  Chip(
                    label: Text(t.tr('自作', 'Custom')),
                    avatar: const Icon(Icons.star, size: 16),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                stat(
                  t.tr('実施回数', 'Times done'),
                  '${used.length}',
                  const Key('detail_count'),
                ),
                stat(
                  t.tr('推定1RM', 'Est. 1RM'),
                  best <= 0
                      ? '-'
                      : (e.isBodyweight
                            ? formatBodyweight(best, unit)
                            : '${formatWeight(best, unit)} ${unit.label}'),
                  const Key('detail_1rm'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    t.tr('レスト', 'Rest'),
                    style: const TextStyle(color: AppTheme.textMedium),
                  ),
                ),
                IconButton(
                  key: const Key('detail_rest_minus'),
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () =>
                      db.setRestOverride(e.id, (rest - 15).clamp(15, 600)),
                ),
                SizedBox(
                  width: 56,
                  child: Text(
                    formatClock(Duration(seconds: rest)),
                    key: const Key('detail_rest'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  key: const Key('detail_rest_plus'),
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: () =>
                      db.setRestOverride(e.id, (rest + 15).clamp(15, 600)),
                ),
              ],
            ),
            if (e.isCustom) ...[
              const Divider(),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('detail_edit'),
                      onPressed: () => _edit(context, db, t),
                      icon: const Icon(Icons.edit_outlined),
                      label: Text(t.tr('編集', 'Edit')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('detail_delete'),
                      onPressed: () => _delete(context, db, t),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.errorRed,
                      ),
                      icon: const Icon(Icons.delete_outline),
                      label: Text(t.delete),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
