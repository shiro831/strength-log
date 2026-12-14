import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import 'chip_scroller.dart';
import 'section_label.dart';

/// Reps offered, in one scrolling row.
const repsOptions = <int>[
  1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, //
  22, 25, 30, 40,
];

/// Tap-to-choose reps in a single row that scrolls sideways.
class RepsPicker extends StatefulWidget {
  const RepsPicker({
    super.key,
    required this.index,
    required this.reps,
    required this.t,
    required this.onChanged,
  });

  final int index;
  final int reps;
  final Strings t;
  final ValueChanged<int> onChanged;

  @override
  State<RepsPicker> createState() => _RepsPickerState();
}

class _RepsPickerState extends State<RepsPicker> {
  @override
  Widget build(BuildContext context) {
    final i = widget.index;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SectionLabel(widget.t.reps),
          ),
        ),
        ChipScroller(
          keyPrefix: 'rep_$i',
          labels: [for (final n in repsOptions) '$n'],
          selectedIndex: repsOptions.indexOf(widget.reps),
          onSelected: (k) => widget.onChanged(repsOptions[k]),
        ),
      ],
    );
  }
}
