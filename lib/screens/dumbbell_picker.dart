import 'package:flutter/material.dart';

import '../data/dumbbell_calc.dart';
import '../data/models/taxonomy.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';
import 'chip_scroller.dart';

String _fmt(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

/// Tap-to-choose dumbbell weights, two pages switched by "軽く" / "重く".
class DumbbellPicker extends StatefulWidget {
  const DumbbellPicker({
    super.key,
    required this.index,
    required this.weightKg,
    required this.unit,
    required this.t,
    required this.onWeightChanged,
  });

  final int index;
  final double weightKg;
  final WeightUnit unit;
  final Strings t;
  final ValueChanged<double> onWeightChanged;

  @override
  State<DumbbellPicker> createState() => _DumbbellPickerState();
}

class _DumbbellPickerState extends State<DumbbellPicker> {
  @override
  Widget build(BuildContext context) {
    final unit = widget.unit;
    final weights = dumbbellWeights(unit);
    final current = kgToDisplay(widget.weightKg, unit);
    final i = widget.index;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            '${widget.t.weight} (${unit.label})',
            style: const TextStyle(fontSize: 12, color: AppTheme.textMedium),
          ),
        ),
        ChipScroller(
          key: ValueKey('db_scroll_${i}_${unit.name}'),
          keyPrefix: 'db_$i',
          labels: [for (final w in weights) _fmt(w)],
          selectedIndex: dumbbellIndexOf(current, unit),
          onSelected: (k) => widget.onWeightChanged(
            (displayToKg(weights[k], unit) * 1000).round() / 1000,
          ),
        ),
      ],
    );
  }
}

/// A dumbbell whose heads grow with the weight (about 2 kg .. 60 kg).
class DumbbellIcon extends StatelessWidget {
  const DumbbellIcon({
    super.key,
    required this.kg,
    this.scale = 1.0,
    this.onDark = false,
  });

  final double kg;
  final double scale;

  /// White version for the coloured banner.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final t = ((kg - 2) / 58).clamp(0.0, 1.0);
    final headH = (20 + 40 * t) * scale;
    final headW = (9 + 11 * t) * scale;
    final dark = onDark ? Colors.white : const Color(0xFF3A3F4B);
    final capC = onDark ? Colors.white70 : const Color(0xFF7A808C);
    final barC = onDark ? Colors.white54 : const Color(0xFFA0A5B0);

    Widget head() => AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: headW,
      height: headH,
      decoration: BoxDecoration(
        color: dark,
        borderRadius: BorderRadius.circular(3 + 3 * t),
      ),
    );
    Widget cap() => AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: 4,
      height: (8 * scale) + headH * 0.45,
      decoration: BoxDecoration(
        color: capC,
        borderRadius: BorderRadius.circular(2),
      ),
    );

    return SizedBox(
      height: 64 * scale,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          cap(),
          const SizedBox(width: 1),
          head(),
          Container(width: 26 * scale, height: 7 * scale, color: barC),
          head(),
          const SizedBox(width: 1),
          cap(),
        ],
      ),
    );
  }
}
