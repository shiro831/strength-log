import 'package:flutter/material.dart';

import '../data/models/exercise_def.dart';
import '../data/models/taxonomy.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';
import 'equipment_icon.dart';
import 'pill_chip.dart';

/// Add / edit dialog for a custom exercise. Resolves to the new definition
/// (keeping [initial]'s id when editing), or null when cancelled.
Future<ExerciseDef?> showExerciseForm(
  BuildContext context, {
  required Strings t,
  ExerciseDef? initial,
}) => showDialog<ExerciseDef>(
  context: context,
  builder: (_) => ExerciseFormDialog(t: t, initial: initial),
);

class ExerciseFormDialog extends StatefulWidget {
  const ExerciseFormDialog({super.key, required this.t, this.initial});
  final Strings t;
  final ExerciseDef? initial;

  @override
  State<ExerciseFormDialog> createState() => _ExerciseFormDialogState();
}

class _ExerciseFormDialogState extends State<ExerciseFormDialog> {
  late final TextEditingController _ja;
  late final TextEditingController _en;
  late Muscle _muscle;
  late Set<Muscle> _secondary;
  late Equipment _equipment;
  late int _rest;
  bool _showError = false;

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    _ja = TextEditingController(text: i?.nameJa ?? '');
    _en = TextEditingController(text: i?.nameEn ?? '');
    _muscle = i?.primary ?? Muscle.chest;
    _secondary = {...?i?.secondary}..remove(_muscle);
    _equipment = i?.equipment ?? Equipment.barbell;
    _rest = i?.defaultRestSec ?? 90;
  }

  @override
  void dispose() {
    _ja.dispose();
    _en.dispose();
    super.dispose();
  }

  String get _name =>
      _ja.text.trim().isNotEmpty ? _ja.text.trim() : _en.text.trim();

  void _save() {
    if (_name.isEmpty) {
      setState(() => _showError = true);
      return;
    }
    final ja = _ja.text.trim();
    final en = _en.text.trim();
    final nameJa = ja.isEmpty ? en : ja;
    final nameEn = en.isEmpty ? ja : en;
    final i = widget.initial;
    final secondary = [
      for (final m in Muscle.values)
        if (_secondary.contains(m) && m != _muscle) m,
    ];
    Navigator.pop(
      context,
      i == null
          ? ExerciseDef(
              id: 'custom_${newId()}',
              nameJa: nameJa,
              nameEn: nameEn,
              primary: _muscle,
              secondary: secondary,
              equipment: _equipment,
              defaultRestSec: _rest,
              isCustom: true,
            )
          : i.copyWith(
              nameJa: nameJa,
              nameEn: nameEn,
              primary: _muscle,
              secondary: secondary,
              equipment: _equipment,
              defaultRestSec: _rest,
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final editing = widget.initial != null;
    return AlertDialog(
      title: Text(
        editing
            ? t.tr('種目を編集', 'Edit exercise')
            : t.tr('種目を追加', 'Add exercise'),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('custom_name_ja'),
              controller: _ja,
              decoration: InputDecoration(
                labelText: t.nameJa,
                errorText: _showError && _name.isEmpty ? t.nameRequired : null,
              ),
            ),
            TextField(
              key: const Key('custom_name_en'),
              controller: _en,
              decoration: InputDecoration(labelText: t.nameEn),
            ),
            const SizedBox(height: 14),
            Text(
              t.equipment,
              style: const TextStyle(color: AppTheme.textMedium, fontSize: 12),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final e in Equipment.values)
                  _EquipTile(
                    key: Key('form_equip_${e.id}'),
                    equipment: e,
                    label: t.equip(e),
                    selected: _equipment == e,
                    onTap: () => setState(() => _equipment = e),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<Muscle>(
              key: const Key('form_muscle'),
              initialValue: _muscle,
              decoration: InputDecoration(labelText: t.primaryMuscle),
              items: [
                for (final m in Muscle.values)
                  DropdownMenuItem(value: m, child: Text(t.muscle(m))),
              ],
              onChanged: (v) => setState(() {
                _muscle = v ?? _muscle;
                _secondary.remove(_muscle); // can't be both main and assist
              }),
            ),
            const SizedBox(height: 12),
            Text(
              t.tr('補助筋 (任意・複数可)', 'Secondary muscles (optional, multiple)'),
              style: const TextStyle(color: AppTheme.textMedium, fontSize: 12),
            ),
            const SizedBox(height: 2),
            Wrap(
              key: const Key('form_secondary'),
              children: [
                for (final m in Muscle.values)
                  if (m != _muscle)
                    PillChip(
                      key: Key('form_sec_${m.id}'),
                      label: t.muscle(m),
                      selected: _secondary.contains(m),
                      onTap: () => setState(() {
                        if (!_secondary.add(m)) _secondary.remove(m);
                      }),
                    ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    t.tr('標準レスト', 'Default rest'),
                    style: const TextStyle(color: AppTheme.textMedium),
                  ),
                ),
                IconButton(
                  key: const Key('form_rest_minus'),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () =>
                      setState(() => _rest = (_rest - 15).clamp(15, 600)),
                ),
                SizedBox(
                  width: 52,
                  child: Text(
                    formatClock(Duration(seconds: _rest)),
                    key: const Key('form_rest_value'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  key: const Key('form_rest_plus'),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: () =>
                      setState(() => _rest = (_rest + 15).clamp(15, 600)),
                ),
              ],
            ),
            if (_equipment == Equipment.bodyweight)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  t.tr(
                    '自重種目は、重さ欄に「追加の重量」を記録します(0でも可)。',
                    'For bodyweight lifts the weight field is the added load (0 is fine).',
                  ),
                  style: const TextStyle(
                    color: AppTheme.textLight,
                    fontSize: 11,
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.cancel),
        ),
        TextButton(
          key: const Key('custom_save'),
          onPressed: _save,
          child: Text(t.save),
        ),
      ],
    );
  }
}

class _EquipTile extends StatelessWidget {
  const _EquipTile({
    super.key,
    required this.equipment,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final Equipment equipment;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = EquipmentIcon.colorOf(equipment);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        width: 74,
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? c : AppTheme.border,
            width: selected ? 2.5 : 1,
          ),
          color: selected ? c.withValues(alpha: 0.06) : null,
        ),
        child: Column(
          children: [
            EquipmentIcon(equipment, size: 38),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                color: selected ? c : AppTheme.textMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
