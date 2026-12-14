import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../theme/app_theme.dart';

/// Reps per page. Both pages have the same size so the height never changes.
const repsPages = <List<int>>[
  [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
  [13, 14, 15, 16, 17, 18, 19, 20, 22, 25, 30, 40],
];

int repsPageFor(int reps) {
  for (var i = 0; i < repsPages.length; i++) {
    if (reps <= repsPages[i].last) return i;
  }
  return repsPages.length - 1;
}

/// Tap-to-choose reps, two pages switched by "少なく" / "多く".
class RepsPicker extends StatefulWidget {
  const RepsPicker({
    super.key,
    required this.index,
    required this.reps,
    required this.t,
    required this.onChanged,
    required this.onTapValue,
  });

  final int index;
  final int reps;
  final Strings t;
  final ValueChanged<int> onChanged;
  final VoidCallback onTapValue;

  @override
  State<RepsPicker> createState() => _RepsPickerState();
}

class _RepsPickerState extends State<RepsPicker> {
  late int _page = repsPageFor(widget.reps);

  @override
  Widget build(BuildContext context) {
    final i = widget.index;
    final page = _page.clamp(0, repsPages.length - 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            SizedBox(
              width: 86,
              child: Text(
                widget.t.reps,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textMedium,
                ),
              ),
            ),
            Expanded(
              child: InkWell(
                key: Key('r_${i}_value'),
                onTap: widget.onTapValue,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    '${widget.reps}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 86),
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
            for (final n in repsPages[page])
              _chip(
                key: Key('rep_${i}_$n'),
                label: '$n',
                selected: n == widget.reps,
                onTap: () => widget.onChanged(n),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: Key('reps_fewer_$i'),
                onPressed: page > 0
                    ? () => setState(() => _page = page - 1)
                    : null,
                icon: const Icon(Icons.chevron_left),
                label: Text(widget.t.tr('少なく', 'Fewer')),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                '${page + 1} / ${repsPages.length}',
                style: const TextStyle(color: AppTheme.textMedium),
              ),
            ),
            Expanded(
              child: OutlinedButton.icon(
                key: Key('reps_more_$i'),
                onPressed: page < repsPages.length - 1
                    ? () => setState(() => _page = page + 1)
                    : null,
                icon: const Icon(Icons.chevron_right),
                iconAlignment: IconAlignment.end,
                label: Text(widget.t.tr('多く', 'More')),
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
