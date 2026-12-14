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

  static const _heights = [104.0, 94.0, 80.0, 64.0, 54.0, 46.0];
  static const _widths = [22.0, 20.0, 18.0, 16.0, 15.0, 14.0];

  Widget _collar() => Container(
    width: 7,
    height: 40,
    decoration: BoxDecoration(
      color: const Color(0xFF374151),
      borderRadius: BorderRadius.circular(2),
    ),
  );

  /// One side of the bar. Heaviest plate sits next to the bar.
  Widget _half(
    List<double> perSide, {
    required bool left,
    required double w,
    required double bar,
    required List<double> plates,
    required void Function(double) setDisplay,
  }) {
    final order = left ? perSide.reversed.toList() : perSide;
    return Expanded(
      child: Stack(
        alignment: Alignment.center,
        children: [
          // sleeve
          Container(
            height: 12,
            decoration: BoxDecoration(
              color: const Color(0xFFB0B7C3),
              borderRadius: BorderRadius.horizontal(
                left: Radius.circular(left ? 4 : 0),
                right: Radius.circular(left ? 0 : 4),
              ),
            ),
          ),
          Align(
            alignment: left ? Alignment.centerRight : Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: left ? Alignment.centerRight : Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var k = 0; k < order.length; k++)
                    GestureDetector(
                      key: Key(
                        'plate_rm${left ? 'l' : ''}_${index}_'
                        '${left ? order.length - 1 - k : k}',
                      ),
                      onTap: () => setDisplay(removePlate(w, bar, order[k])),
                      child: _plateBox(order[k], plates),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _plateBox(double p, List<double> plates) {
    final i = plates.indexOf(p).clamp(0, _heights.length - 1);
    return Container(
      width: _widths[i],
      height: _heights[i],
      margin: const EdgeInsets.symmetric(horizontal: 1),
      decoration: BoxDecoration(
        color: _plateColor(p, unit),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.black26, width: 0.5),
      ),
      alignment: Alignment.center,
      child: RotatedBox(
        quarterTurns: 3,
        child: Text(
          _fmt(p),
          maxLines: 1,
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: i >= 4 ? 9 : 11,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final u = unit.label;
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
          // ---- illustration: plates on both sides of the bar (tap = remove)
          Container(
            key: Key('bar_${index}_${_fmt(bar)}'),
            height: 116,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: Row(
              children: [
                _half(
                  load.perSide,
                  left: true,
                  w: w,
                  bar: bar,
                  plates: plates,
                  setDisplay: setDisplay,
                ),
                _collar(),
                Container(
                  width: 52,
                  height: 18,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFF6B7280),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(
                    '${_fmt(bar)} $u',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                _collar(),
                _half(
                  load.perSide,
                  left: false,
                  w: w,
                  bar: bar,
                  plates: plates,
                  setDisplay: setDisplay,
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            t.tr('プレートをタップで外す', 'Tap a plate to remove it'),
            style: const TextStyle(fontSize: 11, color: AppTheme.textMedium),
          ),
          if (load.belowBar)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                t.tr(
                  'バー(${_fmt(bar)} $u)より軽い重さです',
                  'Lighter than the bar (${_fmt(bar)} $u)',
                ),
                key: Key('plate_below_$index'),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.warningAmber,
                ),
              ),
            )
          else if (load.perSide.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                t.tr('バーのみ', 'Bar only'),
                key: Key('plate_empty_$index'),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textMedium,
                ),
              ),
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
