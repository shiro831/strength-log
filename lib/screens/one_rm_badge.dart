import 'package:flutter/material.dart';

import '../data/models/taxonomy.dart';
import '../data/strength_calc.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';

/// "1RM" = the heaviest weight lifted for exactly one rep (a real single, not
/// an estimate). Updates as soon as a set is logged because the caller passes
/// a [OneRepMax] that already includes today's sets.
///
/// [pendingKg] (log screen only): the weight currently being entered when the
/// reps are set to 1. If it would beat the best, an "update" tag is shown
/// before the set is even logged.
class OneRepMaxBadge extends StatelessWidget {
  const OneRepMaxBadge({
    super.key,
    required this.rm,
    required this.unit,
    required this.t,
    this.pendingKg,
    this.compact = false,
  });

  final OneRepMax rm;
  final WeightUnit unit;
  final Strings t;
  final double? pendingKg;
  final bool compact;

  String _w(double kg) =>
      kg == 0 ? t.tr('自重', 'BW') : '${formatWeight(kg, unit)} ${unit.label}';

  @override
  Widget build(BuildContext context) {
    final actual = rm.actualKg;
    final beats =
        pendingKg != null &&
        pendingKg! > 0 &&
        (actual == null || pendingKg! > actual + 0.0001);

    final String main;
    if (actual != null) {
      main = _w(actual);
    } else {
      main = t.tr('記録なし', 'none yet');
    }

    final notes = <String>[];
    if (rm.todayKg != null && rm.todayKg != actual) {
      notes.add('${t.tr('今日', 'Today')} ${_w(rm.todayKg!)}');
    } else if (rm.todayKg != null) {
      notes.add(t.tr('今日更新', 'set today'));
    }
    if (actual == null && rm.estimatedKg > 0) {
      notes.add(
        '${t.tr('推定', 'Est.')} ${formatWeight(rm.estimatedKg, unit)} ${unit.label}',
      );
    }

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: compact ? 8 : 10),
      decoration: BoxDecoration(
        color: AppTheme.primarySoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.emoji_events_outlined,
            size: 20,
            color: AppTheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.tr('1RM(1回で上げた最高重量)', '1RM (heaviest single rep)'),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.textMedium,
                  ),
                ),
                if (notes.isNotEmpty)
                  Text(
                    notes.join(' · '),
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.textMedium,
                    ),
                  ),
              ],
            ),
          ),
          if (beats)
            Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppTheme.warningAmber,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                t.tr('更新!', 'New!'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          Text(
            main,
            style: TextStyle(
              fontSize: actual == null ? 14 : 20,
              fontWeight: FontWeight.w800,
              color: actual == null ? AppTheme.textMedium : AppTheme.deepBlue,
            ),
          ),
        ],
      ),
    );
  }
}
