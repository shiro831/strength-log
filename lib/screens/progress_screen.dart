import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_database.dart';
import '../data/models/exercise_def.dart';
import '../data/models/taxonomy.dart';
import '../data/models/workout_session.dart';
import '../data/strength_calc.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';

class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key});

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  String? _exerciseId;

  @override
  Widget build(BuildContext context) {
    final db = context.watch<AppDatabase>();
    final st = db.settings;
    final t = Strings(st.isJa);
    final unit = st.unit;
    final sessions = db.finishedSessions();
    final defs = db.exerciseMap();

    // Exercises that actually have working sets, most trained first.
    final counts = <String, int>{};
    for (final s in sessions) {
      for (final e in s.exercises) {
        final n = e.workingSets.length;
        if (n > 0) counts[e.exerciseId] = (counts[e.exerciseId] ?? 0) + n;
      }
    }
    final trained = counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));

    if (sessions.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(t.tr('進捗', 'Progress'))),
        body: Center(
          key: const Key('progress_empty'),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Text(
              t.tr(
                'トレーニングを記録すると、重量の推移や自己ベストがここに表示されます。',
                'Log workouts and your strength trends and records show up here.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.textMedium),
            ),
          ),
        ),
      );
    }

    final selected = trained.contains(_exerciseId)
        ? _exerciseId!
        : (trained.isEmpty ? null : trained.first);

    final week = startOfWeek(DateTime.now());
    final muscleSets = StrengthCalc.weeklySetsPerMuscle(sessions, defs, week);
    final muscles = muscleSets.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final vol = StrengthCalc.weeklyVolume(sessions);
    final lastVol = vol.length > 8 ? vol.sublist(vol.length - 8) : vol;
    final bw = db.allBodyWeights()..sort((a, b) => a.date.compareTo(b.date));

    return Scaffold(
      appBar: AppBar(title: Text(t.tr('進捗', 'Progress'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (selected != null) ...[
            _Section(
              title: t.tr('種目別', 'By exercise'),
              child: _ExerciseProgress(
                key: ValueKey(selected),
                exerciseId: selected,
                trained: trained,
                defs: defs,
                sessions: sessions,
                unit: unit,
                t: t,
                ja: st.isJa,
                onChanged: (v) => setState(() => _exerciseId = v),
              ),
            ),
            const SizedBox(height: 16),
          ],
          _Section(
            title: t.tr('今週の部位別セット数', 'Sets per muscle this week'),
            child: muscles.isEmpty
                ? Text(
                    t.tr('今週の記録はまだありません', 'Nothing logged this week'),
                    key: const Key('muscle_empty'),
                    style: const TextStyle(color: AppTheme.textMedium),
                  )
                : Column(
                    children: [
                      for (final m in muscles)
                        _MuscleBar(
                          label: t.muscle(m.key),
                          value: m.value,
                          max: muscles.first.value,
                          k: Key('muscle_${m.key.id}'),
                        ),
                      const SizedBox(height: 4),
                      Text(
                        t.tr(
                          '主働筋=1セット、補助筋=0.5セットで計算',
                          'Primary = 1 set, secondary = 0.5 set',
                        ),
                        style: const TextStyle(
                          color: AppTheme.textLight,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 16),
          _Section(
            title: t.tr('週間ボリューム', 'Weekly volume'),
            child: SizedBox(
              height: 180,
              child: BarChart(
                BarChartData(
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipItem: (group, gi, rod, ri) => BarTooltipItem(
                        '${rod.toY.round()} ${unit.label}',
                        const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  gridData: const FlGridData(show: false),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: const AxisTitles(),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 24,
                        getTitlesWidget: (v, _) {
                          final i = v.toInt();
                          if (i < 0 || i >= lastVol.length) {
                            return const SizedBox();
                          }
                          final d = lastVol[i].weekStart;
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              '${d.month}/${d.day}',
                              style: const TextStyle(fontSize: 10),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < lastVol.length; i++)
                      BarChartGroupData(
                        x: i,
                        barRods: [
                          BarChartRodData(
                            toY: kgToDisplay(lastVol[i].volumeKg, unit),
                            color: AppTheme.primaryOrange,
                            width: 16,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          _Section(
            title: t.tr('体重', 'Body weight'),
            child: bw.length < 2
                ? Text(
                    bw.isEmpty
                        ? t.tr(
                            '設定タブから体重を記録できます',
                            'Log body weight from the Settings tab',
                          )
                        : '${formatWeight(bw.first.kg, unit)} ${unit.label}'
                              '  (${t.tr('2件以上でグラフ表示', 'chart needs 2+ entries')})',
                    key: const Key('bw_hint'),
                    style: const TextStyle(color: AppTheme.textMedium),
                  )
                : SizedBox(
                    height: 180,
                    child: _LineTrend(
                      key: const Key('bw_chart'),
                      points: [
                        for (final e in bw)
                          (date: e.date, value: kgToDisplay(e.kg, unit)),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: AppTheme.cardDecoration(),
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

class _MuscleBar extends StatelessWidget {
  const _MuscleBar({
    required this.label,
    required this.value,
    required this.max,
    required this.k,
  });
  final String label;
  final double value;
  final double max;
  final Key k;

  @override
  Widget build(BuildContext context) {
    final txt = value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toStringAsFixed(1);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: max <= 0 ? 0 : value / max,
                minHeight: 10,
                backgroundColor: AppTheme.backgroundLight,
                color: AppTheme.primaryOrange,
              ),
            ),
          ),
          SizedBox(
            width: 40,
            child: Text(
              txt,
              key: k,
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}

class _LineTrend extends StatelessWidget {
  const _LineTrend({super.key, required this.points});
  final List<({DateTime date, double value})> points;

  @override
  Widget build(BuildContext context) {
    final t0 = points.first.date.millisecondsSinceEpoch.toDouble();
    const day = 86400000.0;
    final spots = [
      for (final p in points)
        FlSpot((p.date.millisecondsSinceEpoch - t0) / day, p.value),
    ];
    final ys = points.map((p) => p.value);
    var minY = ys.reduce((a, b) => a < b ? a : b);
    var maxY = ys.reduce((a, b) => a > b ? a : b);
    final pad = ((maxY - minY) * 0.2).clamp(1.0, double.infinity);
    minY = (minY - pad).floorToDouble();
    maxY = (maxY + pad).ceilToDouble();
    final maxX = spots.last.x == 0 ? 1.0 : spots.last.x;
    return LineChart(
      LineChartData(
        minY: minY,
        maxY: maxY,
        minX: 0,
        maxX: maxX,
        gridData: const FlGridData(drawVerticalLine: false),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40,
              getTitlesWidget: (v, meta) => v == meta.min || v == meta.max
                  ? const SizedBox()
                  : Text(
                      v.toStringAsFixed(0),
                      style: const TextStyle(fontSize: 10),
                    ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 24,
              interval: maxX / 3,
              getTitlesWidget: (v, meta) {
                if (v == meta.max) return const SizedBox();
                final d = DateTime.fromMillisecondsSinceEpoch(
                  (t0 + v * day).round(),
                );
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    '${d.month}/${d.day}',
                    style: const TextStyle(fontSize: 10),
                  ),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipItems: (touched) => [
              for (final s in touched)
                LineTooltipItem(
                  s.y.toStringAsFixed(1),
                  const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: false,
            color: AppTheme.primaryOrange,
            barWidth: 3,
            dotData: const FlDotData(show: true),
          ),
        ],
      ),
    );
  }
}

class _ExerciseProgress extends StatelessWidget {
  const _ExerciseProgress({
    super.key,
    required this.exerciseId,
    required this.trained,
    required this.defs,
    required this.sessions,
    required this.unit,
    required this.t,
    required this.ja,
    required this.onChanged,
  });

  final String exerciseId;
  final List<String> trained;
  final Map<String, ExerciseDef> defs;
  final List<WorkoutSession> sessions;
  final WeightUnit unit;
  final Strings t;
  final bool ja;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final trend = StrengthCalc.e1rmTrend(exerciseId, sessions);
    final pr = StrengthCalc.prs(exerciseId, sessions);
    final reps = pr.bestWeightAtReps.keys.toList()..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          key: const Key('progress_exercise'),
          initialValue: exerciseId,
          isExpanded: true,
          decoration: const InputDecoration(
            isDense: true,
            border: OutlineInputBorder(),
          ),
          items: [
            for (final id in trained)
              DropdownMenuItem(
                value: id,
                child: Text(
                  defs[id]?.name(ja) ?? id,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _Big(
                label: t.tr('推定1RM (最高)', 'Best e1RM'),
                value: '${formatWeight(pr.bestE1RM, unit)} ${unit.label}',
                k: const Key('pr_e1rm'),
              ),
            ),
            Expanded(
              child: _Big(
                label: t.tr('最大重量', 'Heaviest'),
                value: '${formatWeight(pr.heaviest, unit)} ${unit.label}',
                k: const Key('pr_heaviest'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          t.tr('推定1RMの推移', 'Estimated 1RM trend'),
          style: const TextStyle(color: AppTheme.textMedium, fontSize: 12),
        ),
        const SizedBox(height: 8),
        if (trend.length < 2)
          Text(
            t.tr('2回以上の記録でグラフが表示されます', 'The chart appears after 2+ sessions'),
            key: const Key('trend_hint'),
            style: const TextStyle(color: AppTheme.textLight),
          )
        else
          SizedBox(
            height: 180,
            child: _LineTrend(
              key: const Key('e1rm_chart'),
              points: [
                for (final p in trend)
                  (date: p.date, value: kgToDisplay(p.e1rm, unit)),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Text(
          t.tr('回数別の自己ベスト', 'Best weight by reps'),
          style: const TextStyle(color: AppTheme.textMedium, fontSize: 12),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final r in reps.take(12))
              Chip(
                key: Key('rep_pr_$r'),
                visualDensity: VisualDensity.compact,
                label: Text(
                  '$r${t.tr('回', ' reps')}: '
                  '${formatWeight(pr.bestWeightAtReps[r]!, unit)} ${unit.label}',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _Big extends StatelessWidget {
  const _Big({required this.label, required this.value, required this.k});
  final String label;
  final String value;
  final Key k;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        value,
        key: k,
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
      ),
      Text(
        label,
        style: const TextStyle(color: AppTheme.textMedium, fontSize: 12),
      ),
    ],
  );
}
