import 'models/meal.dart';
import 'models/plan.dart';

enum AdviceKind { protein, kcal, fat, carbs, good, setGoal }

/// One line of "what to do about today's food".
class MealAdvice {
  final AdviceKind kind;

  /// True when something should be fixed (shown in amber); false for praise
  /// or neutral hints.
  final bool warn;
  final String text;
  const MealAdvice(this.kind, this.text, {this.warn = true});
}

/// Protein target per kg of body weight (a common recommendation for people
/// who lift). Used whenever a body weight is logged.
const double kProteinPerKg = 1.6;

/// Compares what was eaten with the goal and says what is missing or too much.
///
/// [late] = the day is (almost) over: a past day, or today from 17:00. Earlier
/// in the day, shortfalls are phrased as "still to eat" rather than "missing".
/// Nothing is returned while no meal is logged.
List<MealAdvice> mealAdvice({
  required MacroTotals total,
  required NutritionGoal? goal,
  required double? bodyKg,
  required bool isToday,
  required int hour,
  required bool ja,
}) {
  String tr(String j, String e) => ja ? j : e;
  if (total.kcal <= 0) return const [];
  final late = !isToday || hour >= 17;
  final g = (goal != null && goal.kcal > 0) ? goal : null;

  // Body weight x 1.6 g wins; the goal's protein is the fallback when no
  // weight has been logged.
  final double? proteinTarget = bodyKg != null && bodyKg > 0
      ? bodyKg * kProteinPerKg
      : (g != null && g.protein > 0 ? g.protein.toDouble() : null);

  final out = <MealAdvice>[];

  if (proteinTarget != null) {
    final short = proteinTarget - total.protein;
    if (short >= _max(5, proteinTarget * 0.1)) {
      final n = short.round();
      final target = proteinTarget.round();
      if (!isToday) {
        out.add(
          MealAdvice(
            AdviceKind.protein,
            tr(
              'この日はたんぱく質が目標より${n}g不足でした(目標${target}g)',
              'Protein was ${n}g under the target (${target}g)',
            ),
          ),
        );
      } else {
        final foods = proteinFoods(short, ja);
        out.add(
          MealAdvice(
            AdviceKind.protein,
            late
                ? tr(
                    'たんぱく質があと${n}g足りません。$foodsで補いましょう',
                    'Protein is ${n}g short. Add $foods',
                  )
                : tr(
                    'たんぱく質は目標までまだ${n}g。次の食事で$foodsを足しましょう',
                    'Protein still ${n}g to go. Add $foods at the next meal',
                  ),
          ),
        );
      }
    }
  }

  if (g != null) {
    final kcalDiff = total.kcal - g.kcal;
    if (late && kcalDiff > g.kcal * 0.10) {
      out.add(
        MealAdvice(
          AdviceKind.kcal,
          tr(
            'カロリーが目標を${kcalDiff.round()}kcal超えています',
            'Calories are ${kcalDiff.round()} kcal over the target',
          ),
        ),
      );
    } else if (late && -kcalDiff > g.kcal * 0.20) {
      out.add(
        MealAdvice(
          AdviceKind.kcal,
          tr(
            'カロリーが目標より${(-kcalDiff).round()}kcal足りません',
            'Calories are ${(-kcalDiff).round()} kcal under the target',
          ),
        ),
      );
    }
    final fatOver = total.fat - g.fat;
    if (fatOver >= _max(5, g.fat * 0.15)) {
      out.add(
        MealAdvice(
          AdviceKind.fat,
          isToday && !late
              ? tr(
                  '脂質が目標より${fatOver.round()}g多め。この後は揚げ物や油を控えめに',
                  'Fat is ${fatOver.round()}g over. Go easy on oil and fried food later',
                )
              : tr(
                  '脂質が目標より${fatOver.round()}g多めです',
                  'Fat is ${fatOver.round()}g over the target',
                ),
        ),
      );
    }
    final carbGap = total.carbs - g.carbs;
    if (late && -carbGap >= _max(20, g.carbs * 0.2)) {
      out.add(
        MealAdvice(
          AdviceKind.carbs,
          isToday
              ? tr(
                  '炭水化物があと${(-carbGap).round()}g足りません。ご飯やバナナ、オートミールなどを',
                  'Carbs are ${(-carbGap).round()}g short. Try rice, a banana or oats',
                )
              : tr(
                  'この日は炭水化物が目標より${(-carbGap).round()}g不足でした',
                  'Carbs were ${(-carbGap).round()}g under the target',
                ),
        ),
      );
    } else if (carbGap >= _max(30, g.carbs * 0.2)) {
      out.add(
        MealAdvice(
          AdviceKind.carbs,
          tr(
            '炭水化物が目標より${carbGap.round()}g多めです',
            'Carbs are ${carbGap.round()}g over the target',
          ),
        ),
      );
    }
  }

  if (out.isEmpty) {
    if (proteinTarget == null && g == null) {
      return [
        MealAdvice(
          AdviceKind.setGoal,
          tr(
            'プランで目標を設定するか体重を記録すると、不足している栄養のアドバイスが出ます',
            'Set a goal in Plan (or log your weight) to get advice on what is missing',
          ),
          warn: false,
        ),
      ];
    }
    return [
      MealAdvice(
        AdviceKind.good,
        isToday
            ? (late
                  ? tr(
                      '今日のPFCは目標どおり。いい食事です!',
                      "Today's macros are on target. Nice!",
                    )
                  : tr('ここまでは順調です。この調子で', 'On track so far. Keep it up'))
            : tr('この日のPFCは目標どおりでした', 'Macros were on target that day'),
        warn: false,
      ),
    ];
  }
  return out.take(3).toList();
}

double _max(double a, double b) => a > b ? a : b;

/// Concrete ways to eat roughly [grams] of protein.
String proteinFoods(double grams, bool ja) {
  if (grams > 60) {
    return ja ? '鶏むね肉・卵・納豆・プロテイン' : 'chicken, eggs, natto and protein shakes';
  }
  // chicken breast ~23 g protein per 100 g, a protein scoop ~20 g
  final chicken = ((grams / 23 * 100) / 10).ceil() * 10;
  final scoops = (grams / 20).ceil().clamp(1, 3);
  return ja
      ? '鶏むね肉${chicken}g かプロテイン$scoops杯'
      : '${chicken}g chicken breast or $scoops protein scoop${scoops > 1 ? 's' : ''}';
}
