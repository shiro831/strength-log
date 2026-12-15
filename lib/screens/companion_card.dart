import 'package:flutter/material.dart';

import '../data/companion.dart';
import '../data/training_stats.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';
import 'streak_message.dart';

/// Home-screen growth companion: a cat or bull terrier that levels up with
/// XP, gets buffer as the big three grow, and only looks tired (never loses
/// anything) when a week was skipped.
class CompanionCard extends StatelessWidget {
  const CompanionCard({
    super.key,
    required this.state,
    required this.kind,
    required this.t,
    this.stats,
  });

  /// Training pace / streak; its one-line message is shown under the pet.
  final TrainingStats? stats;
  final CompanionState state;

  /// 'cat' or 'dog'.
  final String kind;
  final Strings t;

  static String assetFor(String kind, CompanionStage stage, bool tired) {
    final k = kind == 'dog' ? 'dog' : 'cat';
    if (tired) return 'assets/companion/${k}_tired.png';
    final n = switch (stage) {
      CompanionStage.rookie => 1,
      CompanionStage.athlete => 2,
      CompanionStage.buff => 3,
    };
    return 'assets/companion/${k}_$n.png';
  }

  String _stageName() => switch (state.stage) {
    CompanionStage.rookie => t.tr('見習い', 'Rookie'),
    CompanionStage.athlete => t.tr('アスリート', 'Athlete'),
    CompanionStage.buff => t.tr('マッチョ', 'Buff'),
  };

  String _message() {
    final pet = kind == 'dog'
        ? t.tr('ブルテリア', 'bull terrier')
        : t.tr('ねこ', 'cat');
    if (state.tired) {
      return t.tr(
        '$petは少し元気がありません。1回トレーニングすれば復活します',
        'Your $pet looks tired. One workout cheers it right up',
      );
    }
    if (state.xp == 0) {
      return t.tr(
        '最初のトレーニングで$petが育ち始めます',
        'Your first workout starts your $pet growing',
      );
    }
    return t.tr('$petは元気いっぱい!', 'Your $pet is full of energy!');
  }

  String _stageHint() {
    final next = state.nextStageRatio;
    final pct = next == null
        ? 100
        : (state.liftRatio / next * 100).clamp(0, 99).floor();
    final base = state.bodyWeightKnown
        ? ''
        : t.tr(
            '(体重未記録のため${CompanionState.assumedBodyKg.round()}kgで計算)',
            '(no body weight logged, assuming ${CompanionState.assumedBodyKg.round()} kg)',
          );
    final ratio = '${(state.liftRatio).toStringAsFixed(2)}x';
    if (next == null) {
      return t
          .tr(
            'BIG3 合計 / 体重 = $ratio 最高ランク! $base',
            'BIG3 total / body weight = $ratio - top rank! $base',
          )
          .trim();
    }
    return t
        .tr(
          'BIG3 合計 / 体重 = $ratio (次の姿は${next.toStringAsFixed(1)}x、進捗$pct%) $base',
          'BIG3 total / body weight = $ratio (next form at ${next.toStringAsFixed(1)}x, $pct%) $base',
        )
        .trim();
  }

  @override
  Widget build(BuildContext context) {
    final s = state;
    final tired = s.tired;
    final accent = tired ? AppTheme.warningAmber : AppTheme.primary;
    return Container(
      key: const Key('companion_card'),
      decoration: AppTheme.cardDecoration(),
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: 112,
                height: 112,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppTheme.primarySoft,
                        border: Border.all(
                          color: AppTheme.primary.withValues(alpha: 0.25),
                          width: 1.5,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(4),
                      child: Image.asset(
                        assetFor(kind, s.stage, tired),
                        key: Key(
                          'companion_image_${kind}_${tired ? 'tired' : s.stage.name}',
                        ),
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.medium,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Lv.${s.level}',
                          key: const Key('companion_level'),
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: accent,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.primarySoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            _stageName(),
                            key: const Key('companion_stage'),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.deepBlue,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        key: const Key('companion_xp_bar'),
                        value: s.levelProgress.clamp(0.0, 1.0),
                        minHeight: 8,
                        backgroundColor: AppTheme.primarySoft,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'XP ${s.xpIntoLevel} / ${s.xpForNext}',
                      key: const Key('companion_xp'),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.textLight,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _message(),
                      key: const Key('companion_message'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: tired
                            ? AppTheme.warningAmber
                            : AppTheme.textDark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _stageHint(),
                      key: const Key('companion_hint'),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.textMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (stats != null) ...[
            const SizedBox(height: 12),
            _PaceNote(stats: stats!, t: t),
          ],
        ],
      ),
    );
  }
}

/// The weekly-pace / streak message, shown as the pet's comment.
class _PaceNote extends StatelessWidget {
  const _PaceNote({required this.stats, required this.t});
  final TrainingStats stats;
  final Strings t;

  @override
  Widget build(BuildContext context) {
    final m = paceMessage(stats, t);
    return Container(
      key: const Key('streak_message'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: m.color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(m.icon, size: 20, color: m.color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              m.text,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppTheme.textDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
