import 'models/body_weight_entry.dart';
import 'models/energy_profile.dart';
import 'models/meal.dart';
import 'models/workout_session.dart';

/// Net MET of lifting above resting (about 5 MET while training, minus the 1
/// MET already counted in the basal rate). Rest between sets is included,
/// because the session duration includes it.
const double kTrainingNetMet = 4.0;

/// A forgotten, never-finished session must not add a day of "training".
const double kMaxTrainingHours = 3;

/// One day's estimated energy expenditure, split into its parts.
class DayEnergy {
  final double basal;
  final double daily;
  final double training;

  /// Number of workouts and their total minutes that [training] is based on
  /// (the day's actual records), and whether one of them is still running.
  final int sessionCount;
  final int trainingMinutes;
  final bool live;
  const DayEnergy({
    required this.basal,
    required this.daily,
    required this.training,
    this.sessionCount = 0,
    this.trainingMinutes = 0,
    this.live = false,
  });
  double get total => basal + daily + training;
}

/// Mifflin-St Jeor basal metabolic rate in kcal / day.
double basalKcal(EnergyProfile p, double kg) =>
    10 * kg + 6.25 * p.heightCm - 5 * p.age + (p.sex == Sex.male ? 5 : -161);

/// Estimates total daily expenditure: basal rate x everyday activity, plus the
/// training done that day. It is an estimate (typically within +-10-15%).
class EnergyEstimator {
  EnergyEstimator({
    required this.profile,
    required List<BodyWeightEntry> weights,
    required List<WorkoutSession> sessions,
    this.now,
  }) : _weights = ([...weights]..sort((a, b) => a.date.compareTo(b.date))),
       _byDay = {} {
    for (final s in sessions) {
      // A running session counts for today only (time so far); an old one that
      // was never finished is ignored.
      if (s.isInProgress && (now == null || _d(s.startedAt) != _d(now!))) {
        continue;
      }
      _byDay.putIfAbsent(_d(s.startedAt), () => []).add(s);
    }
  }

  final EnergyProfile? profile;

  /// When set, today's unfinished workout is counted by its elapsed time.
  final DateTime? now;
  final List<BodyWeightEntry> _weights;
  final Map<DateTime, List<WorkoutSession>> _byDay;

  static DateTime _d(DateTime x) => DateTime(x.year, x.month, x.day);

  bool get hasProfile => profile != null;
  bool get hasWeight => _weights.isNotEmpty;
  bool get ready => hasProfile && hasWeight;

  /// Body weight in force on [day]: the latest entry on or before that day, or
  /// the earliest later one when the log starts after it.
  double? weightOn(DateTime day) {
    if (_weights.isEmpty) return null;
    final end = _d(day).add(const Duration(days: 1));
    BodyWeightEntry? best;
    for (final w in _weights) {
      if (w.date.isBefore(end)) best = w;
    }
    return (best ?? _weights.first).kg;
  }

  DayEnergy? on(DateTime day) {
    final p = profile;
    final kg = weightOn(day);
    if (p == null || kg == null) return null;
    final basal = basalKcal(p, kg);
    var training = 0.0;
    var seconds = 0;
    var count = 0;
    var live = false;
    for (final s in _byDay[_d(day)] ?? const <WorkoutSession>[]) {
      final secs = s.duration(now: now).inSeconds;
      final hours = (secs / 3600).clamp(0.0, kMaxTrainingHours);
      training += kTrainingNetMet * kg * hours;
      seconds += (hours * 3600).round();
      count++;
      if (s.isInProgress) live = true;
    }
    return DayEnergy(
      basal: basal,
      daily: basal * (p.activity.factor - 1),
      training: training,
      sessionCount: count,
      trainingMinutes: (seconds / 60).round(),
      live: live,
    );
  }
}

/// Macro totals for each calendar day that has at least one meal.
Map<DateTime, MacroTotals> macrosByDay(Iterable<Meal> meals) {
  final by = <DateTime, List<Meal>>{};
  for (final m in meals) {
    by
        .putIfAbsent(DateTime(m.date.year, m.date.month, m.date.day), () => [])
        .add(m);
  }
  return {for (final e in by.entries) e.key: MacroTotals.of(e.value)};
}
