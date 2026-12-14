import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_database.dart';
import '../data/models/routine.dart';
import '../data/models/taxonomy.dart';
import '../l10n/strings.dart';
import '../session/session_controller.dart';
import '../theme/app_theme.dart';
import 'exercise_picker.dart';
import 'today_screen.dart';

class RoutinesScreen extends StatelessWidget {
  const RoutinesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final db = context.watch<AppDatabase>();
    final t = Strings(db.settings.isJa);
    final routines = db.allRoutines();
    final defs = db.exerciseMap();

    return Scaffold(
      appBar: AppBar(title: Text(t.tr('ルーティン', 'Routines'))),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('new_routine'),
        backgroundColor: AppTheme.primary,
        foregroundColor: Colors.white,
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const RoutineEditorScreen()),
        ),
        icon: const Icon(Icons.add),
        label: Text(t.tr('新規作成', 'New routine')),
      ),
      body: routines.isEmpty
          ? Center(
              key: const Key('routines_empty'),
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  t.tr(
                    'ルーティンを作ると、種目・セット数・レップ数・レストを\nまとめて呼び出せます。',
                    'Create a routine to load exercises, sets, reps and rest in one tap.',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.textMedium),
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                for (final r in routines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      key: Key('routine_${r.id}'),
                      decoration: AppTheme.cardDecoration(),
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  r.name,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              IconButton(
                                key: Key('edit_routine_${r.id}'),
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        RoutineEditorScreen(routineId: r.id),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          for (final i in r.items)
                            Text(
                              '${defs[i.exerciseId]?.name(db.settings.isJa) ?? i.exerciseId}'
                              '  ${i.targetSets}×${i.repsMin}-${i.repsMax}',
                              style: const TextStyle(
                                color: AppTheme.textMedium,
                                fontSize: 13,
                              ),
                            ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              key: Key('start_routine_${r.id}'),
                              onPressed: r.items.isEmpty
                                  ? null
                                  : () => _startRoutine(context, r, t),
                              icon: const Icon(Icons.play_arrow),
                              label: Text(t.tr('開始', 'Start')),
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

  Future<void> _startRoutine(BuildContext context, Routine r, Strings t) async {
    final c = context.read<SessionController>();
    if (c.hasActive) {
      // Never overwrite a session in progress: resume it instead.
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t.tr(
              '進行中のトレーニングがあります。再開します。',
              'A workout is already in progress. Resuming it.',
            ),
          ),
        ),
      );
      await openSession(context);
      return;
    }
    await openSession(context, routine: r);
  }
}

class RoutineEditorScreen extends StatefulWidget {
  const RoutineEditorScreen({super.key, this.routineId});
  final String? routineId;

  @override
  State<RoutineEditorScreen> createState() => _RoutineEditorScreenState();
}

class _RoutineEditorScreenState extends State<RoutineEditorScreen> {
  final _name = TextEditingController();
  List<RoutineItem> _items = [];
  late final String _id;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _id = widget.routineId ?? newId();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _load(AppDatabase db) {
    if (_loaded) return;
    _loaded = true;
    for (final r in db.allRoutines()) {
      if (r.id == widget.routineId) {
        _name.text = r.name;
        _items = [...r.items];
      }
    }
  }

  Future<void> _add() async {
    final db = context.read<AppDatabase>();
    final id = await showExercisePicker(context);
    if (id == null) return;
    setState(() {
      _items = [
        ..._items,
        RoutineItem(exerciseId: id, restSec: db.restSecFor(id)),
      ];
    });
  }

  Future<void> _save(Strings t) async {
    final db = context.read<AppDatabase>();
    final nav = Navigator.of(context);
    final name = _name.text.trim();
    if (name.isEmpty || _items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t.tr(
              '名前と種目を1つ以上入力してください',
              'Enter a name and at least one exercise',
            ),
          ),
        ),
      );
      return;
    }
    await db.saveRoutine(
      Routine(id: _id, name: name, items: _items, updatedAt: DateTime.now()),
    );
    nav.pop();
  }

  Future<void> _delete(Strings t) async {
    final db = context.read<AppDatabase>();
    final nav = Navigator.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.tr('このルーティンを削除しますか?', 'Delete this routine?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t.cancel),
          ),
          TextButton(
            key: const Key('confirm_delete_routine'),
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
    await db.deleteRoutine(_id);
    nav.pop();
  }

  void _update(int i, RoutineItem item) =>
      setState(() => _items = [..._items]..[i] = item);

  @override
  Widget build(BuildContext context) {
    final db = context.watch<AppDatabase>();
    _load(db);
    final t = Strings(db.settings.isJa);
    final defs = db.exerciseMap();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.routineId == null
              ? t.tr('ルーティン作成', 'New routine')
              : t.tr('ルーティン編集', 'Edit routine'),
        ),
        actions: [
          if (widget.routineId != null)
            IconButton(
              key: const Key('delete_routine'),
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(t),
            ),
          TextButton(
            key: const Key('save_routine'),
            onPressed: () => _save(t),
            child: Text(t.save),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            key: const Key('routine_name'),
            controller: _name,
            decoration: InputDecoration(
              labelText: t.tr('ルーティン名 (例: 胸の日)', 'Name (e.g. Push day)'),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < _items.length; i++)
            _ItemCard(
              key: ValueKey('item_${i}_${_items[i].exerciseId}'),
              index: i,
              item: _items[i],
              name:
                  defs[_items[i].exerciseId]?.name(db.settings.isJa) ??
                  _items[i].exerciseId,
              t: t,
              canUp: i > 0,
              canDown: i < _items.length - 1,
              onChanged: (v) => _update(i, v),
              onRemove: () => setState(() => _items = [..._items]..removeAt(i)),
              onMove: (d) => setState(() {
                final l = [..._items];
                final it = l.removeAt(i);
                l.insert(i + d, it);
                _items = l;
              }),
            ),
          OutlinedButton.icon(
            key: const Key('routine_add_exercise'),
            onPressed: _add,
            icon: const Icon(Icons.add),
            label: Text(t.addExercise),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({
    super.key,
    required this.index,
    required this.item,
    required this.name,
    required this.t,
    required this.canUp,
    required this.canDown,
    required this.onChanged,
    required this.onRemove,
    required this.onMove,
  });

  final int index;
  final RoutineItem item;
  final String name;
  final Strings t;
  final bool canUp;
  final bool canDown;
  final ValueChanged<RoutineItem> onChanged;
  final VoidCallback onRemove;
  final void Function(int) onMove;

  Widget _row(
    String label,
    String value,
    String keyName,
    VoidCallback minus,
    VoidCallback plus,
  ) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: AppTheme.textMedium),
          ),
        ),
        IconButton(
          key: Key('${keyName}_minus_$index'),
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.remove_circle_outline),
          onPressed: minus,
        ),
        SizedBox(
          width: 64,
          child: Text(
            value,
            key: Key('${keyName}_value_$index'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        IconButton(
          key: Key('${keyName}_plus_$index'),
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.add_circle_outline),
          onPressed: plus,
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  key: Key('item_up_$index'),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.arrow_upward, size: 18),
                  onPressed: canUp ? () => onMove(-1) : null,
                ),
                IconButton(
                  key: Key('item_down_$index'),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.arrow_downward, size: 18),
                  onPressed: canDown ? () => onMove(1) : null,
                ),
                IconButton(
                  key: Key('item_remove_$index'),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: onRemove,
                ),
              ],
            ),
            _row(
              t.tr('セット数', 'Sets'),
              '${item.targetSets}',
              'sets',
              () => onChanged(
                item.copyWith(targetSets: (item.targetSets - 1).clamp(1, 20)),
              ),
              () => onChanged(
                item.copyWith(targetSets: (item.targetSets + 1).clamp(1, 20)),
              ),
            ),
            _row(
              t.tr('レップ数 (最小)', 'Reps (min)'),
              '${item.repsMin}',
              'rmin',
              () {
                final v = (item.repsMin - 1).clamp(1, 100);
                onChanged(item.copyWith(repsMin: v));
              },
              () {
                final v = (item.repsMin + 1).clamp(1, 100);
                onChanged(
                  item.copyWith(
                    repsMin: v,
                    repsMax: v > item.repsMax ? v : item.repsMax,
                  ),
                );
              },
            ),
            _row(
              t.tr('レップ数 (最大)', 'Reps (max)'),
              '${item.repsMax}',
              'rmax',
              () {
                final v = (item.repsMax - 1).clamp(1, 100);
                onChanged(
                  item.copyWith(
                    repsMax: v,
                    repsMin: v < item.repsMin ? v : item.repsMin,
                  ),
                );
              },
              () => onChanged(
                item.copyWith(repsMax: (item.repsMax + 1).clamp(1, 100)),
              ),
            ),
            _row(
              t.tr('レスト', 'Rest'),
              formatClock(Duration(seconds: item.restSec)),
              'rest',
              () => onChanged(
                item.copyWith(restSec: (item.restSec - 15).clamp(15, 600)),
              ),
              () => onChanged(
                item.copyWith(restSec: (item.restSec + 15).clamp(15, 600)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
