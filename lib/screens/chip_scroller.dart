import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// One row of small tap-to-choose buttons. When they do not all fit the row
/// scrolls sideways, and it starts with the selected button in view.
class ChipScroller extends StatefulWidget {
  const ChipScroller({
    super.key,
    required this.keyPrefix,
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
  });

  /// Buttons get the key `<keyPrefix>_<label>`.
  final String keyPrefix;
  final List<String> labels;

  /// -1 when the current value is not one of the buttons.
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const double chipWidth = 46;
  static const double chipHeight = 42;
  static const double gap = 6;

  @override
  State<ChipScroller> createState() => _ChipScrollerState();
}

class _ChipScrollerState extends State<ChipScroller> {
  final _controller = ScrollController();

  double _offsetFor(int i) => i * (ChipScroller.chipWidth + ChipScroller.gap);

  void _reveal({required bool animate}) {
    final i = widget.selectedIndex;
    if (i < 0 || !_controller.hasClients) return;
    final pos = _controller.position;
    final left = _offsetFor(i);
    final right = left + ChipScroller.chipWidth;
    final viewLeft = pos.pixels;
    final viewRight = pos.pixels + pos.viewportDimension;
    if (left >= viewLeft && right <= viewRight) return;
    final target = (left - (pos.viewportDimension - ChipScroller.chipWidth) / 2)
        .clamp(0.0, pos.maxScrollExtent);
    if (animate) {
      _controller.animateTo(
        target,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    } else {
      _controller.jumpTo(target);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _reveal(animate: false);
    });
  }

  @override
  void didUpdateWidget(ChipScroller old) {
    super.didUpdateWidget(old);
    if (old.selectedIndex != widget.selectedIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _reveal(animate: true);
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(
        scrollbars: false,
        dragDevices: PointerDeviceKind.values.toSet(),
      ),
      child: SizedBox(
        height: ChipScroller.chipHeight,
        child: ListView.separated(
          controller: _controller,
          scrollDirection: Axis.horizontal,
          itemCount: widget.labels.length,
          separatorBuilder: (_, _) => const SizedBox(width: ChipScroller.gap),
          itemBuilder: (_, i) {
            final selected = i == widget.selectedIndex;
            return SizedBox(
              width: ChipScroller.chipWidth,
              child: Material(
                color: selected ? AppTheme.primaryOrange : Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(
                    color: selected ? AppTheme.primaryOrange : Colors.black26,
                  ),
                ),
                child: InkWell(
                  key: Key('${widget.keyPrefix}_${widget.labels[i]}'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => widget.onSelected(i),
                  child: Center(
                    child: Text(
                      widget.labels[i],
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: selected ? Colors.white : null,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
