import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_database.dart';
import '../data/models/exercise_def.dart';
import '../data/models/routine.dart';
import '../data/models/taxonomy.dart';
import '../data/models/workout_session.dart';
import '../data/strength_calc.dart';
import '../l10n/format.dart';
import '../l10n/strings.dart';
import '../session/session_controller.dart';
import '../theme/app_theme.dart';
import 'active_session_screen.dart';
import '../data/training_stats.dart';
import 'history_screen.dart';
import 'meals_screen.dart';
import 'steps_card.dart';
import 'streak_card.dart';
import '../data/companion.dart';
import 'companion_card.dart';

/// Opens the live session screen, starting a blank session if none is active.
Future<void> openSession(BuildContext context, {Routine? routine}) async {
  final c = context.read<SessionController>();
  if (!c.hasActive) {
    if (routine != null) {
      await c.startFromRoutine(routine);
    } else {
      await c.start();
    }
  }
  if (!context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const ActiveSessionScreen()),
  );
}

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final db = context.watch<AppDatabase>();
    final c = context.watch<SessionController>();
    final s = db.settings;
    final t = Strings(s.isJa);
    final sessions = db.finishedSessions();
    final week = startOfWeek(DateTime.now());
    final thisWeek = sessions
        .where((x) => !x.startedAt.isBefore(week))
        .toList();
    final weekSets = thisWeek.fold<int>(
      0,
      (n, x) =>
          n + x.exercises.fold<int>(0, (m, e) => m + e.workingSets.length),
    );
    final weekVol = thisWeek.fold<double>(0, (v, x) => v + x.totalVolumeKg);
    final weekBwReps = StrengthCalc.bodyweightReps(thisWeek, db.exerciseMap());
    final stats = TrainingStats.from(sessions, DateTime.now());
    final routines = db.allRoutines();
    final defs = db.exerciseMap();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TitleBanner(ja: s.isJa, now: DateTime.now()),
        const SizedBox(height: 16),
        StreakCard(
          stats: stats,
          t: t,
          muscles: dayMuscleGroups(sessions, defs),
          planned: {for (final d in db.plannedDays()) d.date: d.groups},
        ),
        const SizedBox(height: 16),
        MealsHomeCard(db: db, t: t),
        const SizedBox(height: 16),
        StepsCard(db: db, t: t),
        const SizedBox(height: 16),
        CompanionCard(
          state: CompanionState.from(
            sessions,
            db.allBodyWeights(),
            DateTime.now(),
          ),
          kind: db.settings.companion,
          t: t,
        ),
        const SizedBox(height: 16),
        if (c.hasActive) ...[
          StartWorkoutCard(c: c, t: t),
          const SizedBox(height: 16),
        ],
        Container(
          decoration: AppTheme.cardDecoration(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.tr('今週', 'This week'),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _Stat(
                    key: const Key('stat_days'),
                    label: t.tr('トレーニング日', 'Days'),
                    value: '${StrengthCalc.trainingDaysInWeek(sessions, week)}',
                  ),
                  _Stat(
                    key: const Key('stat_sets'),
                    label: t.tr('セット数', 'Sets'),
                    value: '$weekSets',
                  ),
                  _Stat(
                    key: const Key('stat_volume'),
                    label: t.volume,
                    value: formatVolume(weekVol, s.unit),
                  ),
                  if (weekBwReps > 0)
                    _Stat(
                      key: const Key('stat_bw_reps'),
                      label: t.tr('自重の回数', 'BW reps'),
                      value: '$weekBwReps',
                    ),
                ],
              ),
            ],
          ),
        ),
        if (routines.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            t.tr('ルーティンから開始', 'Start from routine'),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 76,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final r in routines)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: InkWell(
                      key: Key('today_routine_${r.id}'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: c.hasActive
                          ? () => openSession(context)
                          : () => openSession(context, routine: r),
                      child: Container(
                        width: 170,
                        padding: const EdgeInsets.all(12),
                        decoration: AppTheme.cardDecoration(),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              r.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              t.tr(
                                '${r.items.length}種目',
                                '${r.items.length} exercises',
                              ),
                              style: const TextStyle(
                                color: AppTheme.textMedium,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        Text(
          t.tr('最近のトレーニング', 'Recent workouts'),
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 8),
        if (sessions.isEmpty)
          Container(
            key: const Key('today_empty'),
            decoration: AppTheme.cardDecoration(),
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(
                t.tr(
                  'まだ記録がありません。最初のトレーニングを始めましょう。',
                  'No workouts yet. Start your first one.',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.textMedium),
              ),
            ),
          )
        else
          for (final x in sessions.take(3))
            SessionTile(session: x, defs: defs, unit: s.unit, ja: s.isJa),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({super.key, required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        Text(
          label,
          style: const TextStyle(color: AppTheme.textMedium, fontSize: 12),
        ),
      ],
    ),
  );
}

/// Start / resume button of the workout tab (also shown on Home while a
/// session is running).
class StartWorkoutCard extends StatelessWidget {
  const StartWorkoutCard({super.key, required this.c, required this.t});
  final SessionController c;
  final Strings t;

  @override
  Widget build(BuildContext context) {
    final active = c.hasActive;
    return InkWell(
      key: const Key('start_workout_card'),
      borderRadius: BorderRadius.circular(12),
      onTap: () => openSession(context),
      child: Container(
        decoration: AppTheme.cardDecoration(),
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: active
                    ? AppTheme.successGradient
                    : AppTheme.primaryGradient,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                active ? Icons.play_arrow : Icons.add,
                color: Colors.white,
                size: 32,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    active ? t.resumeWorkout : t.startWorkout,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textDark,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    active
                        ? '${t.inProgress} · ${formatClock(c.elapsed())} · '
                              '${c.session?.totalSets ?? 0} ${t.sets}'
                        : t.noExercisesYet,
                    style: const TextStyle(
                      color: AppTheme.textMedium,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppTheme.primary),
          ],
        ),
      ),
    );
  }
}

/// One finished session as a list tile (shared by Today and History).
class SessionTile extends StatelessWidget {
  const SessionTile({
    super.key,
    required this.session,
    required this.defs,
    required this.unit,
    required this.ja,
  });

  final WorkoutSession session;
  final Map<String, ExerciseDef> defs;
  final WeightUnit unit;
  final bool ja;

  @override
  Widget build(BuildContext context) {
    final t = Strings(ja);
    final names = session.exercises
        .map((e) => defs[e.exerciseId]?.name(ja) ?? e.exerciseId)
        .toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        key: Key('session_${session.id}'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => SessionDetailScreen(sessionId: session.id),
          ),
        ),
        child: Container(
          decoration: AppTheme.cardDecoration(),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      formatDate(session.startedAt, ja),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  Text(
                    t.minutesLabel(session.duration()),
                    style: const TextStyle(color: AppTheme.textMedium),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                names.join(' / '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppTheme.textMedium),
              ),
              const SizedBox(height: 6),
              Text(
                () {
                  final b = StrengthCalc.bodyweightSummary(session, defs);
                  if (b.allBodyweight && session.totalVolumeKg == 0) {
                    return formatSetsSummary(
                      sets: b.sets,
                      reps: b.reps,
                      volumeKg: 0,
                      unit: unit,
                      ja: ja,
                      allBodyweight: true,
                    );
                  }
                  final bwReps = StrengthCalc.bodyweightReps([session], defs);
                  return '${session.totalSets} ${t.sets} · '
                      '${formatVolume(session.totalVolumeKg, unit)}'
                      '${bwReps > 0 ? ' · ${t.tr('自重 $bwReps回', 'BW $bwReps reps')}' : ''}';
                }(),
                key: Key('session_summary_${session.id}'),
                style: const TextStyle(fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One-line gradient banner: app name, a short tagline and today's date.
class TitleBanner extends StatelessWidget {
  const TitleBanner({super.key, required this.ja, required this.now});

  final bool ja;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('app_title_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppTheme.primary, Color(0xFF0EA5A5), AppTheme.successGreen],
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          const Text(
            'WinMyDay',
            key: Key('app_title'),
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              ja ? '今日も、勝つ一日に。' : 'Make today a win.',
              key: const Key('app_tagline'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.9),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              formatDateShort(now, ja),
              key: const Key('app_date'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
