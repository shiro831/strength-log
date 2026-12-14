import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_database.dart';
import '../data/coach_context.dart';
import '../data/models/meal.dart';
import '../data/models/plan.dart';
import '../data/models/taxonomy.dart';
import '../data/planner.dart';
import '../data/training_stats.dart';
import '../l10n/format.dart';
import '../l10n/strings.dart';
import '../services/coach.dart';
import '../services/meal_analyzer.dart' show AiErrorKind, AiException;
import '../theme/app_theme.dart';
import 'ai_key_dialog.dart';
import 'energy_profile_dialog.dart';
import 'meal_charts.dart';
import 'section_label.dart';

typedef CoachBuilder = CoachService Function(AppDatabase db);

CoachService _defaultCoach(AppDatabase db) =>
    OpenAiCoach(apiKey: db.openAiKey ?? '', model: db.openAiModel);

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

/// Planning + analysis tab: weekly training plan with an auto schedule that
/// shows on the History calendar, daily nutrition targets with meal ideas,
/// and an AI review of real progress.
class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key, this.coachBuilder = _defaultCoach});
  final CoachBuilder coachBuilder;

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> {
  ScheduleResult? _proposal;

  @override
  Widget build(BuildContext context) {
    final db = context.watch<AppDatabase>();
    final t = Strings(db.settings.isJa);
    return Scaffold(
      appBar: AppBar(title: Text(t.tr('プラン', 'Plan'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          SectionLabel(t.tr('トレーニング計画', 'Training plan')),
          const SizedBox(height: 8),
          _TrainingPlanCard(
            db: db,
            t: t,
            proposal: _proposal,
            onProposal: (p) => setState(() => _proposal = p),
          ),
          const SizedBox(height: 20),
          SectionLabel(t.tr('食事の目標', 'Nutrition goal')),
          const SizedBox(height: 8),
          _GoalCard(db: db, t: t),
          const SizedBox(height: 20),
          SectionLabel(t.tr('AI分析・アドバイス', 'AI review')),
          const SizedBox(height: 8),
          CoachCard(db: db, t: t, builder: widget.coachBuilder),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ training plan

class _TrainingPlanCard extends StatelessWidget {
  const _TrainingPlanCard({
    required this.db,
    required this.t,
    required this.proposal,
    required this.onProposal,
  });
  final AppDatabase db;
  final Strings t;
  final ScheduleResult? proposal;
  final ValueChanged<ScheduleResult?> onProposal;

  static const _wdJa = ['月', '火', '水', '木', '金', '土', '日'];
  static const _wdEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  Future<void> _save(TrainingPlan p) async {
    await db.saveTrainingPlan(p);
    onProposal(null); // an old proposal no longer matches the settings
  }

  ScheduleResult _generate(TrainingPlan plan) => generateSchedule(
    plan: plan,
    today: _today(),
    history: dayMuscleGroups(
      db.finishedSessions(),
      db.exerciseMap(),
      maxGroups: 6,
    ),
  );

  Future<void> _accept(ScheduleResult r) async {
    final today = _today();
    // Keep nothing from the future that was planned before; past days stay.
    final keep = [
      for (final d in db.plannedDays())
        if (d.date.isBefore(today)) d,
    ];
    await db.savePlannedDays([...keep, ...r.days]);
    onProposal(null);
  }

  @override
  Widget build(BuildContext context) {
    final plan = db.trainingPlan ?? const TrainingPlan();
    final saved = [
      for (final d in db.plannedDays())
        if (!d.date.isBefore(_today())) d,
    ];
    final r = proposal;
    return Container(
      key: const Key('plan_card'),
      decoration: AppTheme.cardDecoration(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t.tr('週に何回', 'Sessions per week'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              for (var n = 1; n <= 7; n++)
                ChoiceChip(
                  key: Key('plan_n_$n'),
                  label: Text('$n'),
                  selected: plan.sessionsPerWeek == n,
                  onSelected: (_) => _save(plan.copyWith(sessionsPerWeek: n)),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            t.tr('鍛える部位', 'Body parts'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final g in MuscleGroup.values)
                FilterChip(
                  key: Key('plan_g_${g.name}'),
                  label: Text(g.label(t.ja)),
                  selected: plan.groups.contains(g),
                  onSelected: (on) {
                    final list = [...plan.groups];
                    on ? list.add(g) : list.remove(g);
                    if (list.isEmpty) return; // at least one part
                    _save(plan.copyWith(groups: list));
                  },
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            t.tr('同じ部位の間隔(回復)', 'Recovery between the same part'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              for (final h in [48, 72, 96])
                ChoiceChip(
                  key: Key('plan_rec_$h'),
                  label: Text(t.tr('$h時間', '$h h')),
                  selected: plan.recoveryHours == h,
                  onSelected: (_) => _save(plan.copyWith(recoveryHours: h)),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            t.tr('トレーニングできない曜日', 'Days you cannot train'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: [
              for (var wd = 1; wd <= 7; wd++)
                FilterChip(
                  key: Key('plan_block_$wd'),
                  label: Text((t.ja ? _wdJa : _wdEn)[wd - 1]),
                  selected: plan.blockedWeekdays.contains(wd),
                  onSelected: (on) {
                    final list = [...plan.blockedWeekdays];
                    on ? list.add(wd) : list.remove(wd);
                    if (list.length >= 7) return;
                    _save(plan.copyWith(blockedWeekdays: list));
                  },
                ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('plan_generate'),
              onPressed: () => onProposal(_generate(plan)),
              icon: const Icon(Icons.auto_awesome),
              label: Text(t.tr('4週間のスケジュール案を作る', 'Propose a 4-week schedule')),
            ),
          ),
          if (r != null) ...[
            const SizedBox(height: 12),
            Container(
              key: const Key('plan_proposal'),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.primarySoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.tr('スケジュール案', 'Proposed schedule'),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  _DayList(days: r.days, t: t),
                  const SizedBox(height: 6),
                  Text(
                    r.recoveryConflicts == 0
                        ? t.tr(
                            '同じ部位が回復期間内に重ならないよう配置しています。',
                            'No body part repeats inside the recovery window.',
                          )
                        : t.tr(
                            '回復期間より近い同部位が${r.recoveryConflicts}回あります。回数を減らすか部位を増やすと解消しやすくなります。',
                            '${r.recoveryConflicts} repeat(s) fall inside the recovery window. Fewer sessions or more body parts helps.',
                          ),
                    key: const Key('plan_conflicts'),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textMedium,
                    ),
                  ),
                  if (r.cappedByWeekdays)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        t.tr(
                          '空いている曜日が少ないため、回数を減らして配置しました。',
                          'Fewer sessions were placed because of the blocked weekdays.',
                        ),
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.errorRed,
                        ),
                      ),
                    ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          key: const Key('plan_accept'),
                          onPressed: () => _accept(r),
                          icon: const Icon(Icons.event_available),
                          label: Text(t.tr('カレンダーに反映', 'Add to calendar')),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        key: const Key('plan_regenerate'),
                        onPressed: () => onProposal(_generate(plan)),
                        child: Text(t.tr('作り直す', 'Redo')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          if (saved.isNotEmpty) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    t.tr(
                      'カレンダーに反映済み(${saved.length}日)',
                      'On the calendar (${saved.length} days)',
                    ),
                    key: const Key('plan_saved_title'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton(
                  key: const Key('plan_clear'),
                  onPressed: () => db.savePlannedDays(const []),
                  child: Text(t.tr('消す', 'Clear')),
                ),
              ],
            ),
            _DayList(days: saved.take(6).toList(), t: t),
            if (saved.length > 6)
              Text(
                t.tr(
                  'ほか${saved.length - 6}日 (履歴タブのカレンダーで確認)',
                  '+${saved.length - 6} more (see the History calendar)',
                ),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textMedium,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _DayList extends StatelessWidget {
  const _DayList({required this.days, required this.t});
  final List<PlannedDay> days;
  final Strings t;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final d in days)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                SizedBox(
                  width: 96,
                  child: Text(
                    formatDate(d.date, t.ja),
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                Expanded(
                  child: Text(
                    d.groups.isEmpty
                        ? '-'
                        : d.groups.map((g) => g.label(t.ja)).join(' · '),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

// -------------------------------------------------------------- nutrition

class _GoalCard extends StatelessWidget {
  const _GoalCard({required this.db, required this.t});
  final AppDatabase db;
  final Strings t;

  @override
  Widget build(BuildContext context) {
    final goal = db.nutritionGoal;
    if (goal == null) {
      return Container(
        key: const Key('goal_card'),
        decoration: AppTheme.cardDecoration(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t.tr(
                '1日の目標カロリーとPFCを決めると、今日の達成度と食事の例を表示します。',
                'Set daily calorie and P/F/C targets to see today\'s progress and meal ideas.',
              ),
              style: const TextStyle(color: AppTheme.textMedium, fontSize: 13),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              key: const Key('goal_set'),
              onPressed: () => showGoalDialog(context, db: db, t: t),
              icon: const Icon(Icons.flag),
              label: Text(t.tr('目標を設定', 'Set a goal')),
            ),
          ],
        ),
      );
    }
    final today = _today();
    final total = MacroTotals.of(db.mealsOn(today));
    final suggestions = suggestMeals(goal);
    return Container(
      key: const Key('goal_card'),
      decoration: AppTheme.cardDecoration(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${goal.mode.label(t.ja)} · ${kcalText(goal.kcal)} kcal',
                  key: const Key('goal_title'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              TextButton.icon(
                key: const Key('goal_edit'),
                onPressed: () => showGoalDialog(context, db: db, t: t),
                icon: const Icon(Icons.edit, size: 16),
                label: Text(t.tr('変更', 'Edit')),
              ),
            ],
          ),
          Text(
            t.tr('今日の達成度', 'Today so far'),
            style: const TextStyle(color: AppTheme.textMedium, fontSize: 12),
          ),
          const SizedBox(height: 6),
          _GoalBar(
            keyName: 'goal_bar_kcal',
            label: t.tr('エネルギー', 'Energy'),
            value: total.kcal,
            target: goal.kcal,
            unit: 'kcal',
            color: kIntakeColor,
          ),
          _GoalBar(
            keyName: 'goal_bar_p',
            label: t.tr('たんぱく質', 'Protein'),
            value: total.protein,
            target: goal.protein.toDouble(),
            unit: 'g',
            color: kProteinColor,
          ),
          _GoalBar(
            keyName: 'goal_bar_f',
            label: t.tr('脂質', 'Fat'),
            value: total.fat,
            target: goal.fat.toDouble(),
            unit: 'g',
            color: kFatColor,
          ),
          _GoalBar(
            keyName: 'goal_bar_c',
            label: t.tr('炭水化物', 'Carbs'),
            value: total.carbs,
            target: goal.carbs.toDouble(),
            unit: 'g',
            color: kCarbColor,
          ),
          const Divider(height: 24),
          Text(
            t.tr('食事の提案(目標の配分例)', 'Meal ideas (split of the goal)'),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          for (final s in suggestions)
            Padding(
              key: Key('suggest_${s.slot.id}'),
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${s.slot.label(t.ja)}  ${kcalText(s.kcal)} kcal'
                    '  P${s.p.round()} F${s.f.round()} C${s.c.round()}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    s.items.isEmpty
                        ? '-'
                        : s.items
                              .map(
                                (i) =>
                                    '${t.ja ? i.food.ja : i.food.en}'
                                    ' ${_servings(i, t)}',
                              )
                              .join(' + '),
                    style: const TextStyle(
                      color: AppTheme.textMedium,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          Text(
            t.tr(
              '目安の例です。好みの食材に置き換えて、食事タブに記録してください。',
              'Just examples; swap in what you like and log it in the Meals tab.',
            ),
            style: const TextStyle(color: AppTheme.textLight, fontSize: 11),
          ),
        ],
      ),
    );
  }

  static String _servings(FoodPortion i, Strings t) {
    final unit = t.ja ? i.food.unitJa : i.food.unitEn;
    final n = i.servings;
    final s = n == n.roundToDouble() ? '${n.round()}' : n.toStringAsFixed(1);
    return n == 1 ? unit : '$unit×$s';
  }
}

class _GoalBar extends StatelessWidget {
  const _GoalBar({
    required this.keyName,
    required this.label,
    required this.value,
    required this.target,
    required this.unit,
    required this.color,
  });
  final String keyName;
  final String label;
  final double value;
  final double target;
  final String unit;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ratio = target <= 0 ? 0.0 : (value / target).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(label, style: const TextStyle(fontSize: 13)),
              const Spacer(),
              Text(
                '${kcalText(value)} / ${kcalText(target)} $unit',
                key: Key('${keyName}_text'),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              key: Key(keyName),
              value: ratio,
              minHeight: 8,
              color: color,
              backgroundColor: const Color(0xFFF1F5F9),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dialog to pick a goal mode (auto numbers) and adjust P / F / C by hand.
Future<void> showGoalDialog(
  BuildContext context, {
  required AppDatabase db,
  required Strings t,
}) => showDialog<void>(
  context: context,
  builder: (_) => _GoalDialog(db: db, t: t),
);

class _GoalDialog extends StatefulWidget {
  const _GoalDialog({required this.db, required this.t});
  final AppDatabase db;
  final Strings t;

  @override
  State<_GoalDialog> createState() => _GoalDialogState();
}

class _GoalDialogState extends State<_GoalDialog> {
  late GoalMode _mode = widget.db.nutritionGoal?.mode ?? GoalMode.maintain;
  late final TextEditingController _p = TextEditingController(
    text: '${widget.db.nutritionGoal?.protein ?? ''}',
  );
  late final TextEditingController _f = TextEditingController(
    text: '${widget.db.nutritionGoal?.fat ?? ''}',
  );
  late final TextEditingController _c = TextEditingController(
    text: '${widget.db.nutritionGoal?.carbs ?? ''}',
  );
  String? _note;

  @override
  void dispose() {
    _p.dispose();
    _f.dispose();
    _c.dispose();
    super.dispose();
  }

  int _n(TextEditingController c) => int.tryParse(c.text.trim()) ?? 0;

  /// Fills P/F/C from the body data for [mode]. Returns false without body
  /// data.
  bool _auto(GoalMode mode) {
    final db = widget.db;
    final profile = db.settings.energyProfile;
    final ws = db.allBodyWeights()..sort((a, b) => a.date.compareTo(b.date));
    if (profile == null || ws.isEmpty) return false;
    final kg = ws.last.kg;
    final tdee = estimateDailyKcal(
      profile: profile,
      weightKg: kg,
      plan: db.trainingPlan,
    );
    final g = suggestGoal(mode: mode, weightKg: kg, tdee: tdee);
    _p.text = '${g.protein}';
    _f.text = '${g.fat}';
    _c.text = '${g.carbs}';
    return true;
  }

  void _pick(GoalMode m) {
    final t = widget.t;
    setState(() {
      _mode = m;
      if (m == GoalMode.custom) {
        _note = null;
        return;
      }
      _note = _auto(m)
          ? t.tr(
              '身体情報と週のトレーニング回数から計算した目安です。数字は自由に直せます。',
              'Calculated from your body data and weekly sessions. Edit freely.',
            )
          : t.tr(
              '自動計算には、設定の身体情報(性別・年齢・身長・体重)が必要です。',
              'Auto numbers need your body data (sex, age, height, weight).',
            );
    });
  }

  Future<void> _save() async {
    final g = NutritionGoal(
      mode: _mode,
      protein: _n(_p),
      fat: _n(_f),
      carbs: _n(_c),
    );
    if (g.kcal <= 0) {
      setState(
        () => _note = widget.t.tr(
          'P・F・Cのいずれかを入力してください。',
          'Enter at least one of P / F / C.',
        ),
      );
      return;
    }
    await widget.db.saveNutritionGoal(g);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final kcal = kcalOf(
      _n(_p).toDouble(),
      _n(_f).toDouble(),
      _n(_c).toDouble(),
    );
    Widget field(String k, String label, TextEditingController c) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: TextField(
          key: Key(k),
          controller: c,
          keyboardType: TextInputType.number,
          onChanged: (_) => setState(() => _mode = GoalMode.custom),
          decoration: InputDecoration(labelText: '$label (g)'),
        ),
      ),
    );
    return AlertDialog(
      title: Text(t.tr('1日の目標', 'Daily goal')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              children: [
                for (final m in GoalMode.values)
                  ChoiceChip(
                    key: Key('goal_mode_${m.id}'),
                    label: Text(m.label(t.ja)),
                    selected: _mode == m,
                    onSelected: (_) => _pick(m),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                field('goal_p', t.tr('たんぱく質', 'Protein'), _p),
                field('goal_f', t.tr('脂質', 'Fat'), _f),
                field('goal_c', t.tr('炭水化物', 'Carbs'), _c),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${t.tr('合計', 'Total')}: ${kcalText(kcal)} kcal',
              key: const Key('goal_kcal'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            if (_note != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _note!,
                  key: const Key('goal_note'),
                  style: const TextStyle(
                    color: AppTheme.textMedium,
                    fontSize: 12,
                  ),
                ),
              ),
            if (widget.db.settings.energyProfile == null)
              TextButton(
                onPressed: () =>
                    showEnergyProfileDialog(context, db: widget.db, t: t),
                child: Text(t.tr('身体情報を入力', 'Enter body data')),
              ),
          ],
        ),
      ),
      actions: [
        if (widget.db.nutritionGoal != null)
          TextButton(
            key: const Key('goal_remove'),
            onPressed: () async {
              final nav = Navigator.of(context);
              await widget.db.saveNutritionGoal(null);
              nav.pop();
            },
            child: Text(
              t.tr('目標を消す', 'Remove'),
              style: const TextStyle(color: AppTheme.errorRed),
            ),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.cancel),
        ),
        FilledButton(
          key: const Key('goal_save'),
          onPressed: _save,
          child: Text(t.tr('保存', 'Save')),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------- coach

class CoachCard extends StatefulWidget {
  const CoachCard({
    super.key,
    required this.db,
    required this.t,
    required this.builder,
  });
  final AppDatabase db;
  final Strings t;
  final CoachBuilder builder;

  @override
  State<CoachCard> createState() => _CoachCardState();
}

class _CoachCardState extends State<CoachCard> {
  bool _busy = false;
  String? _error;

  String _errorText(Strings t, AiException e) => switch (e.kind) {
    AiErrorKind.noKey => t.tr('APIキーが未設定です。', 'The API key is not set.'),
    AiErrorKind.badKey => t.tr(
      'APIキーが正しくないか、無効です(401)。キーを確認してください。',
      'The API key is wrong or revoked (401). Check the key.',
    ),
    AiErrorKind.quota => t.tr(
      '利用上限か残高不足です(429)。OpenAIのBilling画面を確認してください。',
      'Rate limit or no credit left (429). Check billing in OpenAI.',
    ),
    AiErrorKind.network => t.tr(
      '通信に失敗しました。電波を確認して、もう一度試してください。',
      'Network error. Check your connection and retry.',
    ),
    AiErrorKind.parse => t.tr(
      'AIの返答を読み取れませんでした。もう一度試してください。',
      'Could not read the AI reply. Try again.',
    ),
    _ =>
      '${t.tr('OpenAIからエラーが返りました', 'OpenAI returned an error')}: ${e.message}',
  };

  Future<void> _run() async {
    final db = widget.db;
    final t = widget.t;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ctx = buildCoachContext(
        now: DateTime.now(),
        settings: db.settings,
        meals: db.allMeals(),
        sessions: db.allSessions(),
        weights: db.allBodyWeights(),
        defs: db.exerciseMap(),
        plan: db.trainingPlan,
        goal: db.nutritionGoal,
      );
      final report = await widget.builder(db).analyze(ctx, ja: t.ja);
      await db.saveCoachReport(jsonEncode(report.toJson()));
      if (!mounted) return;
      setState(() => _busy = false);
    } on AiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _errorText(t, e);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '${t.tr('分析に失敗しました', 'Analysis failed')}: $e';
      });
    }
  }

  Future<void> _apply(CoachReport r) async {
    final g = r.suggestedGoal;
    if (g == null) return;
    final cur = widget.db.nutritionGoal;
    await widget.db.saveNutritionGoal(
      NutritionGoal(
        mode: cur?.mode ?? GoalMode.custom,
        protein: g.protein,
        fat: g.fat,
        carbs: g.carbs,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final db = widget.db;
    final hasKey = db.openAiKey != null;
    final report = CoachReport.tryParse(db.coachReport);
    return Container(
      key: const Key('coach_card'),
      decoration: AppTheme.cardDecoration(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t.tr(
              '過去の食事・トレーニング・体重(直近2週間・8週間・6か月)の数字をAIに送り、目標や食事の見直しをアドバイスします。写真やメモは送りません。',
              'Sends numbers from your meals, workouts and weight (last 2 weeks, 8 weeks, 6 months) to the AI for advice on your goal and food. No photos or notes are sent.',
            ),
            style: const TextStyle(color: AppTheme.textMedium, fontSize: 12),
          ),
          const SizedBox(height: 10),
          if (!hasKey)
            FilledButton.tonalIcon(
              key: const Key('coach_key'),
              onPressed: () => showOpenAiKeyDialog(context, db: db, t: t),
              icon: const Icon(Icons.key),
              label: Text(t.tr('OpenAI APIキーを設定', 'Set OpenAI API key')),
            )
          else
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('coach_run'),
                onPressed: _busy ? null : _run,
                icon: _busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.psychology),
                label: Text(
                  _busy
                      ? t.tr('分析中…', 'Analysing…')
                      : (report == null
                            ? t.tr('AIで分析する', 'Analyse with AI')
                            : t.tr('もう一度分析する', 'Analyse again')),
                ),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                _error!,
                key: const Key('coach_error'),
                style: const TextStyle(color: AppTheme.errorRed, fontSize: 13),
              ),
            ),
          if (report != null) ...[
            const Divider(height: 24),
            _ReportView(
              report: report,
              t: t,
              canApply: report.suggestedGoal != null,
              onApply: () => _apply(report),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReportView extends StatelessWidget {
  const _ReportView({
    required this.report,
    required this.t,
    required this.canApply,
    required this.onApply,
  });
  final CoachReport report;
  final Strings t;
  final bool canApply;
  final VoidCallback onApply;

  Widget _bullets(String title, List<String> items, Key k) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        key: k,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          for (final s in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('・'),
                  Expanded(
                    child: Text(s, style: const TextStyle(fontSize: 14)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = report.suggestedGoal;
    final adjust = report.goalVerdict == 'adjust';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${t.tr('分析日', 'Analysed')}: ${formatDate(report.createdAt, t.ja, withYear: true)}',
          style: const TextStyle(color: AppTheme.textLight, fontSize: 11),
        ),
        const SizedBox(height: 6),
        Text(
          report.summary,
          key: const Key('coach_summary'),
          style: const TextStyle(fontSize: 14),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Container(
            key: const Key('coach_goal'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: adjust
                  ? AppTheme.warningAmber.withValues(alpha: 0.14)
                  : AppTheme.successGreen.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  adjust
                      ? t.tr('目標の見直しをおすすめします', 'Consider changing your goal')
                      : t.tr('今の目標のままでOK', 'Keep your current goal'),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                if (report.goalAdvice.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(report.goalAdvice, style: const TextStyle(fontSize: 14)),
                ],
                if (g != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    '${t.tr('提案', 'Suggested')}: ${g.kcal} kcal · '
                    'P${g.protein} F${g.fat} C${g.carbs}',
                    key: const Key('coach_suggested'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (canApply)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        key: const Key('coach_apply'),
                        onPressed: onApply,
                        child: Text(t.tr('この目標に変更', 'Use this goal')),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
        _bullets(
          t.tr('食事のアドバイス', 'Food advice'),
          report.foodAdvice,
          const Key('coach_food'),
        ),
        _bullets(
          t.tr('トレーニングのアドバイス', 'Training advice'),
          report.trainingAdvice,
          const Key('coach_training'),
        ),
        const SizedBox(height: 12),
        Text(
          t.tr(
            'AIの意見は目安です。消費カロリーは推定値で、医療上のアドバイスではありません。',
            'AI advice is a rough guide. Expenditure is an estimate and this is not medical advice.',
          ),
          style: const TextStyle(color: AppTheme.textLight, fontSize: 11),
        ),
      ],
    );
  }
}
