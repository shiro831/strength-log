import 'package:flutter/material.dart';

import '../data/models/taxonomy.dart';
import '../theme/app_theme.dart';

/// Tiny caption ("胸" / "背中·肩") shown under a flame to tell which body parts
/// were trained that day. Scales down instead of wrapping when space is tight.
class MuscleLabel extends StatelessWidget {
  const MuscleLabel({super.key, required this.groups, required this.ja});
  final List<MuscleGroup> groups;
  final bool ja;

  @override
  Widget build(BuildContext context) {
    if (groups.isEmpty) return const SizedBox(height: 13);
    return SizedBox(
      height: 13,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          groups.map((g) => g.label(ja)).join('·'),
          maxLines: 1,
          style: const TextStyle(
            fontSize: 10,
            height: 1.2,
            fontWeight: FontWeight.w700,
            color: AppTheme.textMedium,
          ),
        ),
      ),
    );
  }
}
