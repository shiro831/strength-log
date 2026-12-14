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

/// Tap plates to build the weight. The plates on the bar are remembered in the
/// order they were tapped (so +20 +10 +5 stays 20 / 10 / 5 and is never
/// re-split into other plates). If the weight is changed elsewhere (stepper or
/// typing), the plates are re-derived from the new weight.
/// Everything is calculated in the user's display unit; the caller stores kg.
class PlateLoader extends StatefulWidget {
  const PlateLoader({
    super.key,
    required this.index,
    required this.weightKg,
    required this.barKg,
    required this.unit,
    required this.t,
    required this.onWeightChanged,
    required this.onBarChanged,
    this.weightRow,
  });

  final int index;
  final double weightKg;
  final double barKg; // stored preference, kg
  final WeightUnit unit;
  final Strings t;
  final ValueChanged<double> onWeightChanged; // kg
  final ValueChanged<double> onBarChanged; // kg
  final Widget? weightRow; // weight -/+ row shown under the illustration

  @override
  State<PlateLoader> createState() => _PlateLoaderState();
}

class _PlateLoaderState extends State<PlateLoader> {
  // Plate height is the same for every weight; only the thickness differs.
  static const _plateHeight = 56.0;
  static const _widths = [24.0, 22.0, 19.0, 16.0, 14.0, 12.0];

  /// Plates on ONE side in the order they were added (nearest the bar first).
  List<double> _stack = [];
  double _leftover = 0;
  bool _below = false;

  double _sum(List<double> l) => l.fold(0.0, (a, b) => a + b);

  /// Keeps [_stack] if it still matches the weight, otherwise re-derives it.
  void _sync(double w, double bar, List<double> plates) {
    final total = bar + 2 * (_sum(_stack) + _leftover);
    if (!_below && (total - w).abs() < 0.01) return;
    if (_below && w < bar - 0.001) return;
    final load = derivePlates(w, bar, plates);
    _stack = [...load.perSide];
    _leftover = load.leftover;
    _below = load.belowBar;
  }

  Widget _collar() => Container(
    width: 7,
    height: 34,
    decoration: BoxDecoration(
      color: const Color(0xFF374151),
      borderRadius: BorderRadius.circular(2),
    ),
  );

  /// One side of the bar. The first plate added sits next to the bar.
  Widget _half({
    required bool left,
    required List<double> plates,
    required void Function(int) onRemove,
  }) {
    final n = _stack.length;
    // Display order from the outer edge of the sleeve towards the bar.
    final order = left
        ? [for (var k = n - 1; k >= 0; k--) k]
        : [for (var k = 0; k < n; k++) k];
    return Expanded(
      child: Stack(
        alignment: Alignment.center,
        children: [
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
                  for (final k in order)
                    GestureDetector(
                      key: Key('plate_rm${left ? 'l' : ''}_${widget.index}_$k'),
                      onTap: () => onRemove(k),
                      child: _plateBox(_stack[k], plates),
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
    final i = plates.indexOf(p).clamp(0, _widths.length - 1);
    return Container(
      width: _widths[i],
      height: _plateHeight,
      margin: const EdgeInsets.symmetric(horizontal: 1),
      decoration: BoxDecoration(
        color: _plateColor(p, widget.unit),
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
    final unit = widget.unit;
    final t = widget.t;
    final index = widget.index;
    final u = unit.label;
    final plates = plateOptions(unit);
    final bar = kgToDisplay(effectiveBarKg(widget.barKg, unit), unit);
    final w = (kgToDisplay(widget.weightKg, unit) * 1000).round() / 1000;
    _sync(w, bar, plates);

    void setDisplay(double v) => widget.onWeightChanged(displayToKg(v, unit));

    void add(double p) {
      final base = _below ? bar : w;
      _stack = [..._stack, p];
      _below = false;
      setDisplay(((base + 2 * p) * 1000).round() / 1000);
    }

    void removeAt(int k) {
      final p = _stack[k];
      _stack = [..._stack]..removeAt(k);
      final v = ((w - 2 * p) * 1000).round() / 1000;
      setDisplay(v < bar ? bar : v);
    }

    void reset() {
      _stack = [];
      _leftover = 0;
      _below = false;
      setDisplay(bar);
    }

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
          // ---- illustration: plates on both sides of the bar (tap = remove)
          Container(
            key: Key('bar_${index}_${_fmt(bar)}'),
            height: 68,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: Row(
              children: [
                _half(left: true, plates: plates, onRemove: removeAt),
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
                _half(left: false, plates: plates, onRemove: removeAt),
              ],
            ),
          ),
          // Fixed-height status line so the buttons below never jump.
          SizedBox(
            height: 20,
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: _below
                    ? Text(
                        t.tr(
                          'バー(${_fmt(bar)} $u)より軽い重さです',
                          'Lighter than the bar (${_fmt(bar)} $u)',
                        ),
                        key: Key('plate_below_$index'),
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.warningAmber,
                        ),
                      )
                    : _leftover > 0
                    ? Text(
                        t.tr(
                          '片側 ${_fmt(_leftover)} $u はプレートで表せません',
                          '${_fmt(_leftover)} $u per side has no matching plate',
                        ),
                        key: Key('plate_leftover_$index'),
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.warningAmber,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ),
          // All plates on ONE row (compact buttons), then bar-only and -/+.
          Row(
            children: [
              for (var k = 0; k < plates.length; k++) ...[
                if (k > 0) const SizedBox(width: 4),
                Expanded(
                  child: _PlateButton(
                    key: Key('plate_add_${index}_${_fmt(plates[k])}'),
                    label: '+${_fmt(plates[k])}',
                    color: _plateColor(plates[k], unit),
                    onTap: () => add(plates[k]),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ActionChip(
                key: Key('plate_reset_$index'),
                avatar: const Icon(Icons.refresh, size: 16),
                label: Text(t.tr('バーのみ', 'Bar only')),
                visualDensity: VisualDensity.compact,
                onPressed: reset,
              ),
              if (widget.weightRow != null) widget.weightRow!,
            ],
          ),
        ],
      ),
    );
  }
}

/// Small outlined plate button; several fit on one row.
class _PlateButton extends StatelessWidget {
  const _PlateButton({
    super.key,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: color, width: 2),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: SizedBox(
          height: 34,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
