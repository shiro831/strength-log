import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Selectable pill used for filters. Material's ChoiceChip clips one-character
/// Japanese labels (胸, 肩) on the web build, so this lays the label out
/// itself with a fixed minimum width and line height.
class PillChip extends StatelessWidget {
  const PillChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
      child: Material(
        color: selected ? AppTheme.primary : Colors.white,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? AppTheme.primary : AppTheme.border,
          ),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 32),
            padding: EdgeInsets.fromLTRB(icon == null ? 14 : 8, 0, 14, 0),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[icon!, const SizedBox(width: 6)],
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.2,
                      fontWeight: FontWeight.w600,
                      color: selected ? Colors.white : AppTheme.textDark,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
