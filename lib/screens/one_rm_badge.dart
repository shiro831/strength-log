import 'package:flutter/material.dart';

import '../data/models/taxonomy.dart';
import '../data/strength_calc.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';

/// "1RM": the heaviest weight actually lifted for exactly one rep. When there
/// is no real single yet, the Epley estimate from all logged sets is shown
/// (marked as an estimate). Updates as soon as a set is logged because the caller passes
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
    this.label,
    this.estimateNote,
    this.liveUpdated = false,
    this.bodyweight = false,
  });

  /// Replaces the default "1RM" caption.
  final String? label;

  /// Replaces the default note under an estimated value.
  final String? estimateNote;

  /// True when the set being entered already raises the shown value.
  final bool liveUpdated;

  final OneRepMax rm;
  final WeightUnit unit;
  final Strings t;
  final double? pendingKg;

  /// Bodyweight lift: values are ADDED loads, shown as BW / BW+15 / BW-10.
  final bool bodyweight;
  final bool compact;

  String _w(double kg) => bodyweight
      ? formatBodyweight(kg, unit)
      : (kg == 0
            ? t.tr('自重', 'BW')
            : '${formatWeight(kg, unit)} ${unit.label}');

  @override
  Widget build(BuildContext context) {
    final actual = rm.actualKg;
    final est = rm.estimatedKg;
    // Shown value: the real single if there is one, otherwise the estimate
    // computed from every logged set (last time, best, today).
    final isEstimate = actual == null && est > 0;
    final shown = actual ?? (est > 0 ? est : null);
    final beats =
        liveUpdated ||
        pendingKg != null &&
            pendingKg! > 0 &&
            shown != null &&
            pendingKg! > shown + 0.0001;

    final String main;
    if (actual != null) {
      main = _w(actual);
    } else if (isEstimate) {
      main =
          '${t.tr('約', '~')}${bodyweight ? formatBodyweight(est, unit) : '${formatWeight(est, unit)} ${unit.label}'}';
    } else {
      main = t.tr('データなし', 'no data');
    }

    final notes = <String>[];
    if (isEstimate) {
      notes.add(
        estimateNote ??
            t.tr('推定値(過去の記録から計算)', 'Estimated from your logged sets'),
      );
    } else if (rm.todayKg != null && rm.todayKg != actual) {
      notes.add('${t.tr('今日', 'Today')} ${_w(rm.todayKg!)}');
    } else if (rm.todayKg != null) {
      notes.add(t.tr('今日更新', 'set today'));
    }
    if (actual != null && est > actual + 0.05) {
      notes.add(
        '${t.tr('推定', 'Est.')} ${bodyweight ? formatBodyweight(est, unit) : '${formatWeight(est, unit)} ${unit.label}'}',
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
                  label ?? '1RM',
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
              fontSize: shown == null ? 14 : 20,
              fontWeight: FontWeight.w800,
              color: shown == null ? AppTheme.textMedium : AppTheme.deepBlue,
            ),
          ),
        ],
      ),
    );
  }
}

/// Replacement for [OneRepMaxBadge] on plain-bodyweight lifts (no added
/// load): a 1RM is meaningless there, so the best single-set rep count is the
/// number to chase. [today] = best set of this session so far (incl. the set
/// being entered), [best] = best of all earlier sessions.
class BestRepsBadge extends StatelessWidget {
  const BestRepsBadge({
    super.key,
    required this.t,
    required this.today,
    required this.best,
    this.compact = false,
  });

  final Strings t;
  final int today;
  final int? best;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final b = best ?? 0;
    final beats = best != null && today > b;
    final shown = today > b ? today : b;
    final note = best == null
        ? (today > 0
              ? t.tr('初めての記録です', 'First record')
              : t.tr('まだ記録がありません', 'No record yet'))
        : beats
        ? t.tr('自己ベスト更新中 (前回までの最高 $b回)', 'New best (previous $b)')
        : today > 0
        ? t.tr(
            '今日の最高 $today回 · あと${b - today + 1}回で更新',
            'Today $today · ${b - today + 1} more to beat it',
          )
        : t.tr('これを超えよう', 'Beat this');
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
                  t.tr('1セットの最高回数', 'Best reps in one set'),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.textMedium,
                  ),
                ),
                Text(
                  note,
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
            shown > 0 ? t.tr('$shown回', '$shown reps') : '-',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppTheme.deepBlue,
            ),
          ),
        ],
      ),
    );
  }
}
