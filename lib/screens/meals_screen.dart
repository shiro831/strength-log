import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_database.dart';
import '../data/meal_advice.dart';
import '../data/models/meal.dart';
import '../l10n/format.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';
import '../util/photo_pick_area.dart';
import '../data/energy.dart';
import 'energy_profile_dialog.dart';
import 'meal_charts.dart';
import 'meal_edit_screen.dart';
import 'meal_presets.dart';
import 'section_label.dart';
import 'tab_request.dart';

/// Day view of the food log: totals for the day (P / F / C and kcal) and the
/// meals eaten, with one-tap photo logging.
class MealsScreen extends StatefulWidget {
  const MealsScreen({super.key, this.now, this.pickImage});

  /// Tests only: replaces the phone's photo menu.
  final Future<Uint8List?> Function()? pickImage;
  final DateTime? now;

  @override
  State<MealsScreen> createState() => _MealsScreenState();
}

class _MealsScreenState extends State<MealsScreen> {
  late DateTime _day = _d(widget.now ?? DateTime.now());

  static DateTime _d(DateTime x) => DateTime(x.year, x.month, x.day);
  DateTime get _today => _d(widget.now ?? DateTime.now());

  void _shift(int n) =>
      setState(() => _day = DateTime(_day.year, _day.month, _day.day + n));

  Future<void> _add() => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => MealEditScreen(day: _day)),
  );

  Future<void> _edit(Meal m) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => MealEditScreen(day: _day, initial: m),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final db = context.watch<AppDatabase>();
    final t = Strings(db.settings.isJa);
    final meals = db.mealsOn(_day);
    final total = MacroTotals.of(meals);
    final isToday = _day == _today;
    final allWeights = db.allBodyWeights();
    final dayAdvice = mealAdvice(
      total: total,
      goal: db.nutritionGoal,
      bodyKg: allWeights.isEmpty ? null : allWeights.first.kg,
      isToday: isToday,
      hour: (widget.now ?? DateTime.now()).hour,
      ja: t.ja,
    );
    final estimator = EnergyEstimator(
      profile: db.settings.energyProfile,
      weights: db.allBodyWeights(),
      sessions: db.allSessions(),
      now: DateTime.now(),
    );

    return Scaffold(
      appBar: AppBar(title: Text(t.tr('食事', 'Meals'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Row(
            children: [
              IconButton(
                key: const Key('meal_prev'),
                icon: const Icon(Icons.chevron_left),
                onPressed: () => _shift(-1),
              ),
              Expanded(
                child: Center(
                  child: Text(
                    isToday
                        ? '${t.tr('今日', 'Today')} · ${formatDate(_day, t.ja)}'
                        : formatDate(_day, t.ja, withYear: true),
                    key: const Key('meal_day_title'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
              IconButton(
                key: const Key('meal_next'),
                icon: const Icon(Icons.chevron_right),
                onPressed: isToday ? null : () => _shift(1),
              ),
            ],
          ),
          const SizedBox(height: 8),
          MacroSummary(total: total, t: t, showShare: false),
          const SizedBox(height: 12),
          QuickMealsCard(day: _day, isToday: isToday, now: widget.now),
          const SizedBox(height: 12),
          MacroDonutCard(total: total, t: t, goal: db.nutritionGoal),
          const SizedBox(height: 12),
          EnergyBalanceCard(
            intakeKcal: total.kcal,
            energy: estimator.on(_day),
            isToday: isToday,
            t: t,
            onSetup: () => showEnergyProfileDialog(context, db: db, t: t),
          ),
          const SizedBox(height: 16),
          if (meals.isEmpty)
            Container(
              key: const Key('meals_empty'),
              decoration: AppTheme.cardDecoration(),
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(
                  t.tr(
                    'まだ食事が記録されていません。\n写真を撮るか、数字を入力して記録できます。',
                    'No meals yet.\nTake a photo or enter the numbers.',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.textMedium),
                ),
              ),
            ),
          for (final m in meals)
            _MealTile(meal: m, t: t, onTap: () => _edit(m)),
          if (dayAdvice.isNotEmpty) ...[
            const SizedBox(height: 4),
            Container(
              decoration: AppTheme.cardDecoration(),
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isToday
                        ? t.tr('今日の食事アドバイス', "Today's food advice")
                        : t.tr('この日の振り返り', 'Review of the day'),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 10),
                  MealAdviceBox(items: dayAdvice),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          SectionLabel(t.tr('推移', 'Trends')),
          const SizedBox(height: 8),
          MealTrendSection(
            end: _day,
            byDay: macrosByDay(db.allMeals()),
            estimator: estimator,
            t: t,
          ),
          if (estimator.ready)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('energy_edit'),
                onPressed: () => showEnergyProfileDialog(context, db: db, t: t),
                icon: const Icon(Icons.tune, size: 18),
                label: Text(t.tr('身体情報を編集', 'Edit body data')),
              ),
            ),
        ],
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton(
            key: const Key('meal_add_manual'),
            heroTag: 'meal_manual',
            tooltip: t.tr('数字を入力', 'Enter numbers'),
            onPressed: () => _add(),
            child: const Icon(Icons.edit_outlined),
          ),
          const SizedBox(height: 10),
          PhotoLogButton(
            key: const Key('meal_add_photo'),
            day: _day,
            tooltip: t.tr('写真で記録', 'Log by photo'),
            testPicker: widget.pickImage,
            builder: (noop) => FloatingActionButton(
              heroTag: 'meal_photo',
              elevation: 4,
              onPressed: noop,
              child: const Icon(Icons.photo_camera_outlined),
            ),
          ),
        ],
      ),
    );
  }
}

/// Camera button: the phone's photo menu opens right on the button (a real,
/// invisible file input sits over it), then the editor opens and analyses.
class PhotoLogButton extends StatelessWidget {
  const PhotoLogButton({
    super.key,
    required this.day,
    required this.tooltip,
    required this.builder,
    this.testPicker,
  });

  final DateTime day;
  final String tooltip;

  /// Draws the button (its onPressed is ignored: the overlay takes the tap).
  final Widget Function(VoidCallback noop) builder;
  final Future<Uint8List?> Function()? testPicker;

  @override
  Widget build(BuildContext context) {
    final t = Strings(context.read<AppDatabase>().settings.isJa);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    return Tooltip(
      message: tooltip,
      child: PhotoPickArea(
        testPicker: testPicker,
        onPicked: (bytes) => navigator.push(
          MaterialPageRoute(
            builder: (_) => MealEditScreen(day: day, initialPhoto: bytes),
          ),
        ),
        onError: (e) => messenger.showSnackBar(
          SnackBar(
            content: Text(
              t.tr('写真を読み込めませんでした: $e', 'Could not read the photo: $e'),
            ),
          ),
        ),
        child: builder(() {}),
      ),
    );
  }
}

/// Big P / F / C numbers plus kcal and an energy-share bar.
class MacroSummary extends StatelessWidget {
  const MacroSummary({
    super.key,
    required this.total,
    required this.t,
    this.showShare = true,
  });
  final bool showShare;
  final MacroTotals total;
  final Strings t;

  @override
  Widget build(BuildContext context) {
    final share = total.energyShare;
    int flex(double v) => (v * 1000).round().clamp(0, 1000);
    return Container(
      key: const Key('macro_summary'),
      decoration: AppTheme.cardDecoration(),
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${total.kcal.round()}',
                key: const Key('total_kcal'),
                style: const TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textDark,
                  height: 1.1,
                ),
              ),
              const SizedBox(width: 4),
              const Padding(
                padding: EdgeInsets.only(bottom: 5),
                child: Text(
                  'kcal',
                  style: TextStyle(color: AppTheme.textMedium),
                ),
              ),
            ],
          ),
          if (showShare) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 8,
                child: total.kcal <= 0
                    ? const ColoredBox(color: AppTheme.border)
                    : Row(
                        children: [
                          if (flex(share.p) > 0)
                            Expanded(
                              flex: flex(share.p),
                              child: const ColoredBox(color: kProteinColor),
                            ),
                          if (flex(share.f) > 0)
                            Expanded(
                              flex: flex(share.f),
                              child: const ColoredBox(color: kFatColor),
                            ),
                          if (flex(share.c) > 0)
                            Expanded(
                              flex: flex(share.c),
                              child: const ColoredBox(color: kCarbColor),
                            ),
                        ],
                      ),
              ),
            ),
            if (total.kcal > 0) ...[
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  t.tr(
                    'エネルギー比  P ${(share.p * 100).round()}% / F ${(share.f * 100).round()}% / C ${(share.c * 100).round()}%',
                    'Energy share  P ${(share.p * 100).round()}% / F ${(share.f * 100).round()}% / C ${(share.c * 100).round()}%',
                  ),
                  style: const TextStyle(
                    color: AppTheme.textMedium,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _MealTile extends StatelessWidget {
  const _MealTile({required this.meal, required this.t, required this.onTap});
  final Meal meal;
  final Strings t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: InkWell(
      key: Key('meal_${meal.id}'),
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        decoration: AppTheme.cardDecoration(),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '${meal.slot.label(t.ja)} · ${formatTime(meal.date)}',
                  style: const TextStyle(
                    color: AppTheme.textMedium,
                    fontSize: 12,
                  ),
                ),
                if (meal.ai) ...[
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.auto_awesome,
                    size: 13,
                    color: AppTheme.primary,
                  ),
                ],
                const Spacer(),
                Text(
                  '${meal.kcal.round()} kcal',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              meal.name,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                _chip('P', meal.protein, kProteinColor),
                const SizedBox(width: 12),
                _chip('F', meal.fat, kFatColor),
                const SizedBox(width: 12),
                _chip('C', meal.carbs, kCarbColor),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  Widget _chip(String l, double g, Color c) => Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: '$l ',
          style: TextStyle(color: c, fontWeight: FontWeight.w800),
        ),
        TextSpan(text: '${formatGrams(g)}g'),
      ],
    ),
    style: const TextStyle(fontSize: 13),
  );
}

/// Compact "today's PFC" card for the home screen. Tapping opens [MealsScreen].
class MealsHomeCard extends StatelessWidget {
  const MealsHomeCard({super.key, required this.db, required this.t});
  final AppDatabase db;
  final Strings t;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final meals = db.mealsOn(today);
    final total = MacroTotals.of(meals);
    final estimator = EnergyEstimator(
      profile: db.settings.energyProfile,
      weights: db.allBodyWeights(),
      sessions: db.allSessions(),
      now: DateTime.now(),
    );
    final spend = estimator.on(today)?.total;
    final goal = db.nutritionGoal;
    final hasGoal = goal != null && goal.kcal > 0;
    final ideal = hasGoal ? goal.energyShare : kReferenceShare;
    final share = total.energyShare;
    final weights = db.allBodyWeights();
    final advice = mealAdvice(
      total: total,
      goal: goal,
      bodyKg: weights.isEmpty ? null : weights.first.kg,
      isToday: true,
      hour: now.hour,
      ja: t.ja,
    );
    return InkWell(
      key: const Key('meals_home_card'),
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        if (requestTab(MainTab.meals)) return;
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const MealsScreen()),
        );
      },
      child: Container(
        decoration: AppTheme.cardDecoration(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.restaurant_outlined,
                  size: 20,
                  color: AppTheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  t.tr('今日の食事', "Today's meals"),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const Spacer(),
                if (meals.isNotEmpty)
                  Text(
                    '${kcalText(total.kcal)} kcal',
                    key: const Key('home_kcal'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                const SizedBox(width: 4),
                PhotoLogButton(
                  key: const Key('home_meal_photo'),
                  day: today,
                  tooltip: t.tr('写真で記録', 'Log by photo'),
                  builder: (noop) => IconButton.filled(
                    visualDensity: VisualDensity.compact,
                    onPressed: noop,
                    icon: const Icon(Icons.photo_camera_outlined, size: 20),
                  ),
                ),
                const Icon(Icons.chevron_right, color: AppTheme.primary),
              ],
            ),
            const SizedBox(height: 10),
            if (meals.isEmpty)
              Row(
                children: [
                  const Icon(
                    Icons.photo_camera_outlined,
                    size: 18,
                    color: AppTheme.textMedium,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      t.tr(
                        '写真を撮ってPFCを記録しよう',
                        'Snap a photo to log your macros',
                      ),
                      style: const TextStyle(color: AppTheme.textMedium),
                    ),
                  ),
                ],
              )
            else
              Row(
                key: const Key('home_macros'),
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  MacroDonutChart(
                    total: total,
                    size: 92,
                    ring: 13,
                    hole: 32,
                    kcalSize: 15,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      children: [
                        _HomeMacro(
                          'P',
                          t.tr('タンパク質', 'Protein'),
                          total.protein,
                          kProteinColor,
                          gap: pfcGap(share.p, ideal.p, t),
                          gapKey: 'home_gap_p',
                        ),
                        _HomeMacro(
                          'F',
                          t.tr('脂質', 'Fat'),
                          total.fat,
                          kFatColor,
                          gap: pfcGap(share.f, ideal.f, t),
                          gapKey: 'home_gap_f',
                        ),
                        _HomeMacro(
                          'C',
                          t.tr('炭水化物', 'Carbs'),
                          total.carbs,
                          kCarbColor,
                          gap: pfcGap(share.c, ideal.c, t),
                          gapKey: 'home_gap_c',
                        ),
                        if (spend != null) ...[
                          const SizedBox(height: 4),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              t.tr(
                                '推定消費 ${kcalText(spend)} kcal',
                                'Est. spend ${kcalText(spend)} kcal',
                              ),
                              key: const Key('home_spend'),
                              style: const TextStyle(
                                color: AppTheme.textMedium,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            if (meals.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                hasGoal
                    ? t.tr(
                        'ずれ = エネルギー比の、目標との差',
                        'Gap = energy share vs your goal',
                      )
                    : t.tr(
                        'ずれ = エネルギー比の、標準(P20/F25/C55)との差',
                        'Gap = energy share vs standard P20/F25/C55',
                      ),
                key: const Key('home_gap_basis'),
                style: const TextStyle(
                  color: AppTheme.textMedium,
                  fontSize: 10,
                ),
              ),
              if (advice.isNotEmpty) ...[
                const SizedBox(height: 12),
                MealAdviceBox(items: advice),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _HomeMacro extends StatelessWidget {
  const _HomeMacro(
    this.letter,
    this.label,
    this.grams,
    this.color, {
    this.gap,
    this.gapKey,
  });
  final String letter;
  final String label;
  final double grams;
  final Color color;
  final ({String label, Color color, bool ok})? gap;
  final String? gapKey;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text('$letter  $label', style: const TextStyle(fontSize: 13)),
        ),
        Text(
          '${formatGrams(grams)}g',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        if (gap != null)
          SizedBox(
            width: 62,
            child: Text(
              gap!.label,
              key: gapKey == null ? null : Key(gapKey!),
              textAlign: TextAlign.right,
              style: TextStyle(
                color: gap!.color,
                fontWeight: FontWeight.w800,
                fontSize: 11,
              ),
            ),
          ),
      ],
    ),
  );
}
