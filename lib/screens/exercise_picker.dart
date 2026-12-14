import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_database.dart';
import '../data/models/exercise_def.dart';
import '../data/models/taxonomy.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';

/// Bottom-sheet picker. Resolves to the chosen exercise id, or null.
Future<String?> showExercisePicker(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => const _ExercisePicker(),
  );
}

class _ExercisePicker extends StatefulWidget {
  const _ExercisePicker();

  @override
  State<_ExercisePicker> createState() => _ExercisePickerState();
}

class _ExercisePickerState extends State<_ExercisePicker> {
  String _query = '';
  Muscle? _muscle;

  @override
  Widget build(BuildContext context) {
    final db = context.watch<AppDatabase>();
    final t = Strings(db.settings.isJa);
    final ja = db.settings.isJa;

    final all = db.exerciseMap().values.toList()
      ..sort((a, b) {
        final m = a.primary.index.compareTo(b.primary.index);
        return m != 0 ? m : a.name(ja).compareTo(b.name(ja));
      });
    final list = all
        .where((e) => _muscle == null || e.primary == _muscle)
        .where((e) => e.matches(_query))
        .toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.92,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, controller) => Column(
        children: [
          const SizedBox(height: 8),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppTheme.textLight,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    t.chooseExercise,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _createCustom(context, t),
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(t.createCustom),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              key: const Key('exercise_search'),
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
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(t.all),
                    selected: _muscle == null,
                    onSelected: (_) => setState(() => _muscle = null),
                  ),
                ),
                for (final m in Muscle.values)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(t.muscle(m)),
                      selected: _muscle == m,
                      onSelected: (_) => setState(() => _muscle = m),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? Center(
                    child: Text(
                      t.noMatches,
                      style: const TextStyle(color: AppTheme.textMedium),
                    ),
                  )
                : ListView.builder(
                    controller: controller,
                    itemCount: list.length,
                    itemBuilder: (context, i) {
                      final e = list[i];
                      return ListTile(
                        key: Key('pick_${e.id}'),
                        title: Text(e.name(ja)),
                        subtitle: Text(
                          '${t.muscle(e.primary)} · ${t.equip(e.equipment)}'
                          '${e.isCustom ? ' · ★' : ''}',
                        ),
                        onTap: () => Navigator.pop(context, e.id),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _createCustom(BuildContext context, Strings t) async {
    final db = context.read<AppDatabase>();
    final navigator = Navigator.of(context);
    final created = await showDialog<ExerciseDef>(
      context: context,
      builder: (_) => _CustomExerciseDialog(t: t),
    );
    if (created == null) return;
    await db.saveCustomExercise(created);
    navigator.pop(created.id);
  }
}

class _CustomExerciseDialog extends StatefulWidget {
  const _CustomExerciseDialog({required this.t});
  final Strings t;

  @override
  State<_CustomExerciseDialog> createState() => _CustomExerciseDialogState();
}

class _CustomExerciseDialogState extends State<_CustomExerciseDialog> {
  final _ja = TextEditingController();
  final _en = TextEditingController();
  Muscle _muscle = Muscle.chest;
  Equipment _equipment = Equipment.barbell;
  bool _showError = false;

  @override
  void dispose() {
    _ja.dispose();
    _en.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    return AlertDialog(
      title: Text(t.createCustom),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
            const SizedBox(height: 12),
            DropdownButtonFormField<Muscle>(
              initialValue: _muscle,
              decoration: InputDecoration(labelText: t.primaryMuscle),
              items: [
                for (final m in Muscle.values)
                  DropdownMenuItem(value: m, child: Text(t.muscle(m))),
              ],
              onChanged: (v) => setState(() => _muscle = v ?? _muscle),
            ),
            DropdownButtonFormField<Equipment>(
              initialValue: _equipment,
              decoration: InputDecoration(labelText: t.equipment),
              items: [
                for (final e in Equipment.values)
                  DropdownMenuItem(value: e, child: Text(t.equip(e))),
              ],
              onChanged: (v) => setState(() => _equipment = v ?? _equipment),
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
          onPressed: () {
            if (_name.isEmpty) {
              setState(() => _showError = true);
              return;
            }
            final ja = _ja.text.trim();
            final en = _en.text.trim();
            Navigator.pop(
              context,
              ExerciseDef(
                id: 'custom_${newId()}',
                nameJa: ja.isEmpty ? en : ja,
                nameEn: en.isEmpty ? ja : en,
                primary: _muscle,
                equipment: _equipment,
                isCustom: true,
              ),
            );
          },
          child: Text(t.save),
        ),
      ],
    );
  }

  String get _name =>
      _ja.text.trim().isNotEmpty ? _ja.text.trim() : _en.text.trim();
}
