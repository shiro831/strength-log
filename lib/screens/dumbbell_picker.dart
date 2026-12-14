import 'package:flutter/material.dart';

import '../data/dumbbell_calc.dart';
import '../data/models/taxonomy.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';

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
    required this.onTapValue,
  });

  final int index;
  final double weightKg;
  final WeightUnit unit;
  final Strings t;
  final ValueChanged<double> onWeightChanged;
  final VoidCallback onTapValue;

  @override
  State<DumbbellPicker> createState() => _DumbbellPickerState();
}

class _DumbbellPickerState extends State<DumbbellPicker> {
  late int _page = dumbbellPageFor(
    kgToDisplay(widget.weightKg, widget.unit),
    widget.unit,
  );

  @override
  void didUpdateWidget(DumbbellPicker old) {
    super.didUpdateWidget(old);
    if (old.unit != widget.unit) {
      _page = dumbbellPageFor(
        kgToDisplay(widget.weightKg, widget.unit),
        widget.unit,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final unit = widget.unit;
    final pages = dumbbellPages(unit);
    final page = _page.clamp(0, pages.length - 1);
    final current = kgToDisplay(widget.weightKg, unit);
    final i = widget.index;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            SizedBox(
              width: 86,
              child: Text(
                '${widget.t.weight} (${unit.label})',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textMedium,
                ),
              ),
            ),
            Expanded(
              child: InkWell(
                key: Key('w_${i}_value'),
                onTap: widget.onTapValue,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _DumbbellIcon(
                        key: Key('db_icon_$i'),
                        kg: widget.weightKg,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        formatWeight(widget.weightKg, unit),
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Keeps the number centred against the label on the left.
            const SizedBox(width: 8),
          ],
        ),
        GridView.count(
          crossAxisCount: 6,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          childAspectRatio: 1.25,
          children: [
            for (final w in pages[page])
              _chip(
                key: Key('db_${i}_${_fmt(w)}'),
                label: _fmt(w),
                selected: (w - current).abs() < 0.01,
                onTap: () => widget.onWeightChanged(
                  ((displayToKg(w, unit)) * 1000).round() / 1000,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: Key('db_lighter_$i'),
                onPressed: page > 0
                    ? () => setState(() => _page = page - 1)
                    : null,
                icon: const Icon(Icons.chevron_left),
                label: Text(widget.t.tr('軽く', 'Lighter')),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                '${page + 1} / ${pages.length}',
                key: Key('db_page_$i'),
                style: const TextStyle(color: AppTheme.textMedium),
              ),
            ),
            Expanded(
              child: OutlinedButton.icon(
                key: Key('db_heavier_$i'),
                onPressed: page < pages.length - 1
                    ? () => setState(() => _page = page + 1)
                    : null,
                icon: const Icon(Icons.chevron_right),
                iconAlignment: IconAlignment.end,
                label: Text(widget.t.tr('重く', 'Heavier')),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _chip({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? AppTheme.primaryOrange : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: selected ? AppTheme.primaryOrange : Colors.black26,
        ),
      ),
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: selected ? Colors.white : null,
            ),
          ),
        ),
      ),
    );
  }
}

/// A dumbbell whose heads grow with the weight (about 2 kg .. 60 kg).
class _DumbbellIcon extends StatelessWidget {
  const _DumbbellIcon({super.key, required this.kg});

  final double kg;

  @override
  Widget build(BuildContext context) {
    final t = ((kg - 2) / 58).clamp(0.0, 1.0);
    final headH = 20 + 40 * t;
    final headW = 9 + 11 * t;
    const dark = Color(0xFF3A3F4B);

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
      height: 8 + headH * 0.45,
      decoration: BoxDecoration(
        color: const Color(0xFF7A808C),
        borderRadius: BorderRadius.circular(2),
      ),
    );

    return SizedBox(
      height: 64,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          cap(),
          const SizedBox(width: 1),
          head(),
          Container(width: 26, height: 7, color: const Color(0xFFA0A5B0)),
          head(),
          const SizedBox(width: 1),
          cap(),
        ],
      ),
    );
  }
}
