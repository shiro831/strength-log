import 'package:flutter/material.dart';

import '../data/app_database.dart';
import '../data/models/body_weight_entry.dart';
import '../data/models/energy_profile.dart';
import '../data/models/taxonomy.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';

/// Sex / age / height / everyday activity / current weight: everything the
/// energy-expenditure estimate needs. Weight is saved as a normal body-weight
/// log entry, so the weight chart and the estimate stay in sync.
Future<void> showEnergyProfileDialog(
  BuildContext context, {
  required AppDatabase db,
  required Strings t,
}) => showDialog<void>(
  context: context,
  builder: (_) => _EnergyProfileDialog(db: db, t: t),
);

class _EnergyProfileDialog extends StatefulWidget {
  const _EnergyProfileDialog({required this.db, required this.t});
  final AppDatabase db;
  final Strings t;

  @override
  State<_EnergyProfileDialog> createState() => _EnergyProfileDialogState();
}

class _EnergyProfileDialogState extends State<_EnergyProfileDialog> {
  late String? _sex = widget.db.settings.sex;
  late String _activity = widget.db.settings.activity;
  late final TextEditingController _age = TextEditingController(
    text: widget.db.settings.age?.toString() ?? '',
  );
  late final TextEditingController _height = TextEditingController(
    text: widget.db.settings.heightCm == null
        ? ''
        : _trim(widget.db.settings.heightCm!),
  );
  late final TextEditingController _weight;
  late final WeightUnit _unit = widget.db.settings.unit;
  String? _error;

  static String _trim(double v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

  @override
  void initState() {
    super.initState();
    final w = widget.db.allBodyWeights();
    _weight = TextEditingController(
      text: w.isEmpty
          ? ''
          : _trim((kgToDisplay(w.first.kg, _unit) * 10).round() / 10),
    );
  }

  @override
  void dispose() {
    _age.dispose();
    _height.dispose();
    _weight.dispose();
    super.dispose();
  }

  double? _num(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(',', '.'));

  Future<void> _save() async {
    final t = widget.t;
    final age = int.tryParse(_age.text.trim());
    final h = _num(_height);
    final w = _num(_weight);
    if (_sex == null) {
      setState(() => _error = t.tr('性別を選んでください', 'Choose a sex'));
      return;
    }
    if (age == null || age < 10 || age > 100) {
      setState(() => _error = t.tr('年齢は10〜100で入力してください', 'Age must be 10-100'));
      return;
    }
    if (h == null || h < 100 || h > 250) {
      setState(
        () =>
            _error = t.tr('身長は100〜250cmで入力してください', 'Height must be 100-250 cm'),
      );
      return;
    }
    if (w == null || w <= 0 || w > 700) {
      setState(() => _error = t.tr('体重を入力してください', 'Enter your weight'));
      return;
    }
    final db = widget.db;
    await db.saveSettings(
      db.settings.copyWith(
        sex: _sex,
        age: age,
        heightCm: h,
        activity: _activity,
      ),
    );
    final latest = db.allBodyWeights();
    final kg = displayToKg(w, _unit);
    final changed = latest.isEmpty || (latest.first.kg - kg).abs() > 0.04;
    if (changed) {
      await db.saveBodyWeight(
        BodyWeightEntry(id: newId(), date: DateTime.now(), kg: kg),
      );
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    return AlertDialog(
      title: Text(t.tr('消費カロリーの推定', 'Energy expenditure')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final s in Sex.values)
                  ChoiceChip(
                    key: Key('energy_sex_${s.id}'),
                    label: Text(t.tr(s.ja, s.en)),
                    selected: _sex == s.id,
                    onSelected: (_) => setState(() => _sex = s.id),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('energy_age'),
                    controller: _age,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: t.tr('年齢', 'Age'),
                      suffixText: t.tr('歳', 'y'),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    key: const Key('energy_height'),
                    controller: _height,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: t.tr('身長', 'Height'),
                      suffixText: 'cm',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('energy_weight'),
              controller: _weight,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: t.tr('現在の体重', 'Current weight'),
                suffixText: _unit.label,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              t.tr('トレーニング以外の1日の活動量', 'Daily activity outside training'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            for (final a in ActivityLevel.values)
              InkWell(
                key: Key('energy_act_${a.id}'),
                onTap: () => setState(() => _activity = a.id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Icon(
                        _activity == a.id
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off,
                        size: 20,
                        color: _activity == a.id
                            ? AppTheme.primary
                            : AppTheme.textLight,
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(t.tr(a.ja, a.en))),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 4),
            Text(
              t.tr(
                '基礎代謝(Mifflin-St Jeor式)× 活動量 + その日のトレーニング時間から推定します。実際との誤差は±10〜15%ほどあります。',
                'Estimated from basal rate (Mifflin-St Jeor) x activity + that day\'s training time. Expect about +-10-15% error.',
              ),
              style: const TextStyle(color: AppTheme.textLight, fontSize: 11),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                key: const Key('energy_error'),
                style: const TextStyle(color: AppTheme.errorRed, fontSize: 13),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.cancel),
        ),
        FilledButton(
          key: const Key('energy_save'),
          onPressed: _save,
          child: Text(t.save),
        ),
      ],
    );
  }
}
