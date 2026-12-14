import 'package:flutter/material.dart';

import '../data/models/taxonomy.dart';
import '../data/plate_calc.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';

String _fmt(double v) {
  final r = (v * 100).round() / 100;
  if (r == r.roundToDouble()) return r.toStringAsFixed(0);
  return r.toString();
}

Color _plateColor(double plate, WeightUnit unit) {
  if (unit == WeightUnit.kg) {
    if (plate >= 25) return const Color(0xFFD32F2F);
    if (plate >= 20) return const Color(0xFF1565C0);
    if (plate >= 15) return const Color(0xFFF9A825);
    if (plate >= 10) return const Color(0xFF2E7D32);
    if (plate >= 5) return const Color(0xFF757575);
    if (plate >= 2.5) return const Color(0xFF424242);
    return const Color(0xFF9E9E9E);
  }
  if (plate >= 45) return const Color(0xFF1565C0);
  if (plate >= 35) return const Color(0xFFF9A825);
  if (plate >= 25) return const Color(0xFF2E7D32);
  if (plate >= 10) return const Color(0xFF757575);
  return const Color(0xFF424242);
}

/// Pick a bar and tap plates to build the weight. Everything is shown and
/// calculated in the user's display unit; the caller stores kilograms.
class PlateLoader extends StatelessWidget {
  const PlateLoader({
    super.key,
    required this.index,
    required this.weightKg,
    required this.barKg,
    required this.unit,
    required this.t,
    required this.onWeightChanged,
    required this.onBarChanged,
  });

  final int index;
  final double weightKg;
  final double barKg; // stored preference, kg
  final WeightUnit unit;
  final Strings t;
  final ValueChanged<double> onWeightChanged; // kg
  final ValueChanged<double> onBarChanged; // kg

  @override
  Widget build(BuildContext context) {
    final u = unit.label;
    final bars = barOptions(unit);
    final plates = plateOptions(unit);
    final bar = kgToDisplay(effectiveBarKg(barKg, unit), unit);
    final w = (kgToDisplay(weightKg, unit) * 1000).round() / 1000;
    final load = derivePlates(w, bar, plates);

    void setDisplay(double v) => onWeightChanged(displayToKg(v, unit));

    return Container(
      key: Key('plate_loader_$index'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.backgroundLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t.tr('バーとプレートで入力', 'Load the bar'),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppTheme.textMedium,
            ),
          ),
          const SizedBox(height: 8),
          // ---- bar
          Row(
            children: [
              SizedBox(
                width: 36,
                child: Text(
                  t.tr('バー', 'Bar'),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textMedium,
                  ),
                ),
              ),
              for (final b in bars)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    key: Key('bar_${index}_${_fmt(b)}'),
                    label: Text('${_fmt(b)} $u'),
                    selected: (b - bar).abs() < 0.06,
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) {
                      setDisplay(changeBar(w, bar, b, plates));
                      onBarChanged(displayToKg(b, unit));
                    },
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          // ---- loaded plates (tap to remove)
          Text(
            t.tr('片側のプレート (タップで外す)', 'Plates per side (tap to remove)'),
            style: const TextStyle(fontSize: 11, color: AppTheme.textMedium),
          ),
          const SizedBox(height: 6),
          if (load.belowBar)
            Text(
              t.tr(
                'バー(${_fmt(bar)} $u)より軽い重さです',
                'Lighter than the bar (${_fmt(bar)} $u)',
              ),
              key: Key('plate_below_$index'),
              style: const TextStyle(fontSize: 12, color: AppTheme.warningAmber),
            )
          else if (load.perSide.isEmpty)
            Text(
              t.tr('バーのみ', 'Bar only'),
              key: Key('plate_empty_$index'),
              style: const TextStyle(fontSize: 12, color: AppTheme.textMedium),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var i = 0; i < load.perSide.length; i++)
                  InkWell(
                    key: Key('plate_rm_${index}_$i'),
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => setDisplay(
                      removePlate(w, bar, load.perSide[i]),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: _plateColor(load.perSide[i], unit),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        _fmt(load.perSide[i]),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          if (load.leftover > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                t.tr(
                  '片側 ${_fmt(load.leftover)} $u はプレートで表せません',
                  '${_fmt(load.leftover)} $u per side has no matching plate',
                ),
                key: Key('plate_leftover_$index'),
                style: const TextStyle(
                  fontSize: 11,
                  color: AppTheme.warningAmber,
                ),
              ),
            ),
          const SizedBox(height: 10),
          // ---- plate buttons (tap to add a pair)
          Text(
            t.tr('プレートを追加 (左右に1枚ずつ)', 'Add plates (one on each side)'),
            style: const TextStyle(fontSize: 11, color: AppTheme.textMedium),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final p in plates)
                ActionChip(
                  key: Key('plate_add_${index}_${_fmt(p)}'),
                  label: Text('+${_fmt(p)}'),
                  visualDensity: VisualDensity.compact,
                  side: BorderSide(color: _plateColor(p, unit), width: 2),
                  onPressed: () => setDisplay(addPlate(w, bar, p)),
                ),
              ActionChip(
                key: Key('plate_reset_$index'),
                avatar: const Icon(Icons.refresh, size: 16),
                label: Text(t.tr('バーのみ', 'Bar only')),
                visualDensity: VisualDensity.compact,
                onPressed: () => setDisplay(bar),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // ---- live total
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                t.tr('合計', 'Total'),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textMedium,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${formatWeight(weightKg, unit)} $u',
                key: Key('plate_total_$index'),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryOrange,
                ),
              ),
            ],
          ),
          if (!load.belowBar)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                load.perSide.isEmpty
                    ? '${_fmt(bar)} $u'
                    : '${_fmt(bar)} + (${load.perSide.map(_fmt).join(' + ')}) × 2',
                key: Key('plate_formula_$index'),
                style: const TextStyle(
                  fontSize: 11,
                  color: AppTheme.textMedium,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
