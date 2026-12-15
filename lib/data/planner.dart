import 'dart:math' as math;

import 'models/energy_profile.dart';
import 'models/meal.dart';
import 'models/plan.dart';
import 'models/taxonomy.dart';
import 'energy.dart';

// ------------------------------------------------------------- training plan

/// Order used to cut the week into sessions when there are fewer sessions than
/// body parts (neighbouring parts end up together: push / pull / legs).
const _splitOrder = [
  MuscleGroup.chest,
  MuscleGroup.shoulders,
  MuscleGroup.arms,
  MuscleGroup.back,
  MuscleGroup.legs,
  MuscleGroup.core,
  MuscleGroup.bwUpper,
  MuscleGroup.bwLower,
];

int _dayNo(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

class ScheduleResult {
  final List<PlannedDay> days;

  /// Times the same body part falls closer than the recovery interval (to a
  /// planned or an already logged workout). 0 = the proposal is clean.
  final int recoveryConflicts;

  /// True when the plan asks for more sessions than the available weekdays.
  final bool cappedByWeekdays;
  const ScheduleResult(
    this.days,
    this.recoveryConflicts, {
    this.cappedByWeekdays = false,
  });
}

/// Days of rest needed between two sessions of the same body part.
int recoveryGapDays(TrainingPlan p) => (p.recoveryHours / 24).ceil();

/// Proposes training days for [weeks] weeks starting with the week of [today]
/// (days before today are skipped). Sessions are spread evenly over the
/// available weekdays; body parts are spread so that the same part is not hit
/// again inside the recovery interval, taking [history] (day -> parts already
/// trained) into account.
ScheduleResult generateSchedule({
  required TrainingPlan plan,
  required DateTime today,
  Map<DateTime, List<MuscleGroup>> history = const {},
  int weeks = 4,
}) {
  final t0 = _day(today);
  final monday = t0.subtract(Duration(days: t0.weekday - 1));
  final avail = [
    for (var wd = 1; wd <= 7; wd++)
      if (!plan.blockedWeekdays.contains(wd)) wd,
  ];
  if (avail.isEmpty) return const ScheduleResult([], 0);
  final n = math.min(plan.sessionsPerWeek, avail.length);
  final capped = plan.sessionsPerWeek > avail.length;

  final dates = <DateTime>[];
  for (var w = 0; w < weeks; w++) {
    for (var i = 0; i < n; i++) {
      final wd = avail[(i * avail.length / n).floor()];
      final d = DateTime(
        monday.year,
        monday.month,
        monday.day + w * 7 + wd - 1,
      );
      if (!d.isBefore(t0)) dates.add(d);
    }
  }

  final groups = [
    for (final g in _splitOrder)
      if (plan.groups.contains(g)) g,
  ];
  if (groups.isEmpty || dates.isEmpty) {
    return ScheduleResult(
      [for (final d in dates) PlannedDay(d, const [])],
      0,
      cappedByWeekdays: capped,
    );
  }

  // Template used for a week: one body-part list per session.
  List<List<MuscleGroup>> chunks = const [];
  if (n < groups.length) {
    final base = groups.length ~/ n;
    final extra = groups.length % n;
    var at = 0;
    chunks = [];
    for (var i = 0; i < n; i++) {
      final size = base + (i < extra ? 1 : 0);
      chunks.add(groups.sublist(at, at + size));
      at += size;
    }
  }
  List<MuscleGroup> pick(int k, int offset) => n < groups.length
      ? chunks[(k + offset) % n]
      : [groups[(k + offset) % groups.length]];

  final gap = recoveryGapDays(plan);
  final hist = <MapEntry<int, MuscleGroup>>[
    for (final e in history.entries)
      for (final g in e.value) MapEntry(_dayNo(e.key), g),
  ];

  int conflictsFor(List<PlannedDay> days) {
    var c = 0;
    for (var i = 0; i < days.length; i++) {
      final no = _dayNo(days[i].date);
      for (final g in days[i].groups) {
        for (final h in hist) {
          if (h.value == g && no - h.key >= 0 && no - h.key < gap) c++;
        }
        for (var j = 0; j < i; j++) {
          if (days[j].groups.contains(g) && no - _dayNo(days[j].date) < gap) {
            c++;
          }
        }
      }
    }
    return c;
  }

  List<PlannedDay> build(int offset) => [
    for (var k = 0; k < dates.length; k++)
      PlannedDay(dates[k], pick(k, offset)),
  ];

  var best = build(0);
  var bestC = conflictsFor(best);
  final tries = math.max(n < groups.length ? n : groups.length, 1);
  for (var o = 1; o < tries && bestC > 0; o++) {
    final cand = build(o);
    final c = conflictsFor(cand);
    if (c < bestC) {
      best = cand;
      bestC = c;
    }
  }
  return ScheduleResult(best, bestC, cappedByWeekdays: capped);
}

// ---------------------------------------------------------------- nutrition

/// Rough daily expenditure used to size the goal: basal x everyday activity
/// plus the average planned training per day (about 1 h per session).
double estimateDailyKcal({
  required EnergyProfile profile,
  required double weightKg,
  TrainingPlan? plan,
}) {
  final basal = basalKcal(profile, weightKg);
  final perWeek = (plan?.sessionsPerWeek ?? 3).toDouble();
  final training = kTrainingNetMet * weightKg * 1.0 * perWeek / 7;
  return basal * profile.activity.factor + training;
}

/// A starting goal for [mode] from expenditure [tdee] and body weight.
NutritionGoal suggestGoal({
  required GoalMode mode,
  required double weightKg,
  required double tdee,
}) {
  final delta = switch (mode) {
    GoalMode.cut => -400.0,
    GoalMode.bulk => 300.0,
    _ => 0.0,
  };
  final kcal = math.max(1200.0, tdee + delta);
  final proteinG = (weightKg * (mode == GoalMode.cut ? 2.0 : 1.8))
      .roundToDouble();
  final fatG = math.max(weightKg * 0.6, kcal * 0.25 / 9).roundToDouble();
  final carbsG = math.max(0.0, (kcal - proteinG * 4 - fatG * 9) / 4);
  return NutritionGoal(
    mode: mode,
    protein: proteinG.round(),
    fat: fatG.round(),
    carbs: (carbsG / 5).round() * 5,
  );
}

class Food {
  final String ja;
  final String en;
  final String unitJa; // one serving, e.g. "1個"
  final String unitEn;
  final double p, f, c; // per serving
  const Food(
    this.ja,
    this.en,
    this.unitJa,
    this.unitEn,
    this.p,
    this.f,
    this.c,
  );
  double get kcal => kcalOf(p, f, c);
}

const _rice = Food('ご飯', 'Rice', '150g', '150 g', 3.8, 0.5, 55);
const _oats = Food('オートミール', 'Oatmeal', '40g', '40 g', 5, 2.5, 27);
const _banana = Food('バナナ', 'Banana', '1本', '1', 1, 0.3, 22);
const _egg = Food('卵', 'Eggs', '2個', '2', 12, 10, 1);
const _natto = Food('納豆', 'Natto', '1パック', '1 pack', 8, 5, 6);
const _yogurt = Food('ギリシャヨーグルト', 'Greek yogurt', '100g', '100 g', 10, 0.5, 4);
const _chicken = Food('鶏むね肉', 'Chicken breast', '150g', '150 g', 33, 4, 0);
const _salmon = Food('鮭', 'Salmon', '1切れ', '1 fillet', 20, 8, 0);
const _tofu = Food('豆腐', 'Tofu', '1/2丁', 'half block', 10, 6, 2);
const _pork = Food('豚ヒレ肉', 'Pork loin', '120g', '120 g', 26, 4, 0);
const _protein = Food('プロテイン', 'Protein shake', '1杯', '1 scoop', 20, 1.5, 3);
const _milk = Food('牛乳', 'Milk', '200ml', '200 ml', 6.6, 7.6, 9.6);

class FoodPortion {
  final Food food;
  final double servings;
  const FoodPortion(this.food, this.servings);
  double get p => food.p * servings;
  double get f => food.f * servings;
  double get c => food.c * servings;
  double get kcal => kcalOf(p, f, c);
}

class MealSuggestion {
  final MealSlot slot;
  final List<FoodPortion> items;
  const MealSuggestion(this.slot, this.items);
  double get p => items.fold(0.0, (s, i) => s + i.p);
  double get f => items.fold(0.0, (s, i) => s + i.f);
  double get c => items.fold(0.0, (s, i) => s + i.c);
  double get kcal => kcalOf(p, f, c);
}

double _half(double v) => (v * 2).round() / 2;

/// Splits the daily goal over breakfast / lunch / dinner / snack and fills
/// each with common foods: protein sources first, then a staple for carbs.
List<MealSuggestion> suggestMeals(NutritionGoal g) {
  const shares = {
    MealSlot.breakfast: 0.25,
    MealSlot.lunch: 0.30,
    MealSlot.dinner: 0.30,
    MealSlot.snack: 0.15,
  };
  const proteins = {
    MealSlot.breakfast: [_egg, _natto, _yogurt],
    MealSlot.lunch: [_chicken, _salmon],
    MealSlot.dinner: [_salmon, _pork, _tofu],
    MealSlot.snack: [_protein, _yogurt],
  };
  const staples = {
    MealSlot.breakfast: _oats,
    MealSlot.lunch: _rice,
    MealSlot.dinner: _rice,
    MealSlot.snack: _banana,
  };
  final out = <MealSuggestion>[];
  for (final slot in MealSlot.values) {
    final share = shares[slot]!;
    final tp = g.protein * share;
    final tc = g.carbs * share;
    final items = <FoodPortion>[];
    var gotP = 0.0;
    for (final food in proteins[slot]!) {
      final need = tp - gotP;
      if (need < food.p * 0.4) break;
      final s = _half(need / food.p).clamp(0.5, 3.0).toDouble();
      items.add(FoodPortion(food, s));
      gotP += food.p * s;
      if (gotP >= tp * 0.9) break;
    }
    final staple = staples[slot]!;
    var gotC = items.fold(0.0, (s, i) => s + i.c);
    final sc = _half((tc - gotC) / staple.c).clamp(0.0, 3.0).toDouble();
    if (sc >= 0.5) {
      items.add(FoodPortion(staple, sc));
      gotC += staple.c * sc;
    }
    out.add(MealSuggestion(slot, items));
  }
  return out;
}

/// All foods the suggestions can use (for tests / future pickers).
const allFoods = [
  _rice,
  _oats,
  _banana,
  _egg,
  _natto,
  _yogurt,
  _chicken,
  _salmon,
  _tofu,
  _pork,
  _protein,
  _milk,
];
