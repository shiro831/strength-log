import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_database.dart';
import '../data/models/meal.dart';
import '../data/models/meal_preset.dart';
import '../data/models/taxonomy.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';
import 'meal_edit_screen.dart' show parseGrams;
import 'pill_chip.dart';

/// One-tap logging of the user's typical meals for the shown [day].
class QuickMealsCard extends StatelessWidget {
  const QuickMealsCard({
    super.key,
    required this.day,
    required this.isToday,
    this.now,
  });
  final DateTime day;
  final bool isToday;
  final DateTime? now;

  Future<void> _log(BuildContext context, MealPreset p) async {
    final db = context.read<AppDatabase>();
    final t = Strings(db.settings.isJa);
    final messenger = ScaffoldMessenger.of(context);
    final meal = p.toMeal(
      mealId: 'meal_${newId()}',
      day: day,
      now: now ?? DateTime.now(),
      isToday: isToday,
    );
    await db.saveMeal(meal);
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 4),
          content: Text(
            t.tr(
              '${meal.slot.ja}に「${p.name}」を記録しました (${p.kcal.round()} kcal)',
              'Logged "${p.name}" as ${meal.slot.en} (${p.kcal.round()} kcal)',
            ),
          ),
          action: SnackBarAction(
            key: const Key('quick_undo'),
            label: t.tr('取り消す', 'Undo'),
            onPressed: () => db.deleteMeal(meal.id),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final db = context.watch<AppDatabase>();
    final t = Strings(db.settings.isJa);
    final presets = db.mealPresets();
    return Container(
      key: const Key('quick_meals'),
      decoration: AppTheme.cardDecoration(),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.bolt, size: 18, color: AppTheme.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  t.tr('ワンタップ記録', 'Quick add'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              TextButton.icon(
                key: const Key('quick_manage'),
                onPressed: () => showMealPresetsSheet(context),
                icon: const Icon(Icons.tune, size: 18),
                label: Text(t.tr('編集', 'Edit')),
              ),
            ],
          ),
          if (presets.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4, right: 6),
              child: Text(
                t.tr(
                  'よく食べるものを登録すると、ワンタップで記録できます。',
                  'Add the foods you eat often to log them in one tap.',
                ),
                key: const Key('quick_empty'),
                style: const TextStyle(
                  color: AppTheme.textMedium,
                  fontSize: 13,
                ),
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in presets)
                  _QuickTile(preset: p, t: t, onTap: () => _log(context, p)),
              ],
            ),
        ],
      ),
    );
  }
}

class _QuickTile extends StatelessWidget {
  const _QuickTile({
    required this.preset,
    required this.t,
    required this.onTap,
  });
  final MealPreset preset;
  final Strings t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppTheme.primary.withValues(alpha: 0.08),
    borderRadius: BorderRadius.circular(12),
    child: InkWell(
      key: Key('quick_${preset.id}'),
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 80),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              preset.name,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            const SizedBox(height: 2),
            Text(
              'P${formatGrams(preset.protein)} · ${preset.kcal.round()} kcal',
              style: const TextStyle(color: AppTheme.textMedium, fontSize: 11),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Bottom sheet to add, edit, reorder-free delete and reset the presets.
Future<void> showMealPresetsSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ChangeNotifierProvider<AppDatabase>.value(
        value: context.read<AppDatabase>(),
        child: const _PresetsSheet(),
      ),
    );

class _PresetsSheet extends StatelessWidget {
  const _PresetsSheet();

  Future<void> _edit(BuildContext context, MealPreset? p) async {
    final db = context.read<AppDatabase>();
    final result = await showDialog<MealPreset>(
      context: context,
      builder: (_) => PresetEditDialog(initial: p, isJa: db.settings.isJa),
    );
    if (result == null) return;
    final list = [...db.mealPresets()];
    final i = list.indexWhere((e) => e.id == result.id);
    if (i >= 0) {
      list[i] = result;
    } else {
      list.add(result);
    }
    await db.saveMealPresets(list);
  }

  Future<void> _delete(BuildContext context, MealPreset p) async {
    final db = context.read<AppDatabase>();
    await db.saveMealPresets([
      for (final e in db.mealPresets())
        if (e.id != p.id) e,
    ]);
  }

  Future<void> _reset(BuildContext context) async {
    final db = context.read<AppDatabase>();
    final t = Strings(db.settings.isJa);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.tr('初期の一覧に戻しますか?', 'Restore the default list?')),
        content: Text(
          t.tr('登録した内容はすべて置き換わります。', 'Everything you added will be replaced.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t.cancel),
          ),
          TextButton(
            key: const Key('preset_reset_ok'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t.tr('戻す', 'Restore')),
          ),
        ],
      ),
    );
    if (ok == true) await db.saveMealPresets(defaultMealPresets(t.ja));
  }

  @override
  Widget build(BuildContext context) {
    final db = context.watch<AppDatabase>();
    final t = Strings(db.settings.isJa);
    final presets = db.mealPresets();
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Text(
              t.tr('ワンタップ記録の内容', 'Quick add items'),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              t.tr(
                'タップすると、表示中の日の食事として記録されます。数値は目安なので、自分の食べ方に合わせて直してください。',
                'Tapping one logs it on the day you are viewing. Numbers are estimates - adjust them to how you eat.',
              ),
              style: const TextStyle(color: AppTheme.textMedium, fontSize: 12),
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final p in presets)
                  ListTile(
                    key: Key('preset_${p.id}'),
                    title: Text(
                      p.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${p.slot?.label(t.ja) ?? t.tr('時間帯で自動', 'Auto')} · '
                      'P${formatGrams(p.protein)} F${formatGrams(p.fat)} '
                      'C${formatGrams(p.carbs)} · ${p.kcal.round()} kcal',
                      style: const TextStyle(fontSize: 12),
                    ),
                    onTap: () => _edit(context, p),
                    trailing: IconButton(
                      key: Key('preset_del_${p.id}'),
                      tooltip: t.delete,
                      icon: const Icon(
                        Icons.delete_outline,
                        color: AppTheme.errorRed,
                      ),
                      onPressed: () => _delete(context, p),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Row(
              children: [
                TextButton(
                  key: const Key('preset_reset'),
                  onPressed: () => _reset(context),
                  child: Text(t.tr('初期に戻す', 'Restore defaults')),
                ),
                const Spacer(),
                FilledButton.icon(
                  key: const Key('preset_add'),
                  onPressed: () => _edit(context, null),
                  icon: const Icon(Icons.add),
                  label: Text(t.tr('追加', 'Add')),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Create / edit one preset.
class PresetEditDialog extends StatefulWidget {
  const PresetEditDialog({super.key, this.initial, required this.isJa});
  final MealPreset? initial;
  final bool isJa;

  @override
  State<PresetEditDialog> createState() => _PresetEditDialogState();
}

class _PresetEditDialogState extends State<PresetEditDialog> {
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _p = TextEditingController(text: _fmt(widget.initial?.protein));
  late final _f = TextEditingController(text: _fmt(widget.initial?.fat));
  late final _c = TextEditingController(text: _fmt(widget.initial?.carbs));
  late MealSlot? _slot = widget.initial?.slot;

  static String _fmt(double? v) => v == null || v == 0 ? '' : formatGrams(v);

  @override
  void dispose() {
    _name.dispose();
    _p.dispose();
    _f.dispose();
    _c.dispose();
    super.dispose();
  }

  double get _kcal =>
      kcalOf(parseGrams(_p.text), parseGrams(_f.text), parseGrams(_c.text));

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    Navigator.pop(
      context,
      MealPreset(
        id: widget.initial?.id ?? 'preset_${newId()}',
        name: name,
        slot: _slot,
        protein: parseGrams(_p.text),
        fat: parseGrams(_f.text),
        carbs: parseGrams(_c.text),
      ),
    );
  }

  Widget _field(String key, TextEditingController c, String label) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: TextField(
        key: Key(key),
        controller: c,
        onChanged: (_) => setState(() {}),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textAlign: TextAlign.center,
        decoration: InputDecoration(
          labelText: label,
          suffixText: 'g',
          isDense: true,
          floatingLabelBehavior: FloatingLabelBehavior.always,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = Strings(widget.isJa);
    return AlertDialog(
      title: Text(
        widget.initial == null
            ? t.tr('よく食べるものを追加', 'Add quick item')
            : t.tr('内容を編集', 'Edit quick item'),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('preset_name'),
              controller: _name,
              autofocus: widget.initial == null,
              decoration: InputDecoration(
                labelText: t.tr('名前', 'Name'),
                hintText: t.tr('例: プロテイン', 'e.g. Protein shake'),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              t.tr('記録する時間帯', 'Meal slot'),
              style: const TextStyle(color: AppTheme.textMedium, fontSize: 12),
            ),
            Wrap(
              children: [
                PillChip(
                  key: const Key('preset_slot_auto'),
                  label: t.tr('自動', 'Auto'),
                  selected: _slot == null,
                  onTap: () => setState(() => _slot = null),
                ),
                for (final s in MealSlot.values)
                  PillChip(
                    key: Key('preset_slot_${s.id}'),
                    label: s.label(t.ja),
                    selected: _slot == s,
                    onTap: () => setState(() => _slot = s),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _field('preset_p', _p, 'P ${t.tr('たんぱく質', 'Protein')}'),
                _field('preset_f', _f, 'F ${t.tr('脂質', 'Fat')}'),
                _field('preset_c', _c, 'C ${t.tr('炭水化物', 'Carbs')}'),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '${_kcal.round()} kcal',
              key: const Key('preset_kcal'),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.cancel),
        ),
        FilledButton(
          key: const Key('preset_save'),
          onPressed: _submit,
          child: Text(t.save),
        ),
      ],
    );
  }
}
