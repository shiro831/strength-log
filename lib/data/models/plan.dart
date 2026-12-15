import 'meal.dart';
import 'taxonomy.dart';

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

MuscleGroup? _groupByName(Object? n) {
  for (final g in MuscleGroup.values) {
    if (g.name == n) return g;
  }
  return null;
}

/// How often and which body parts the user wants to train.
class TrainingPlan {
  /// Workouts per week (1..7).
  final int sessionsPerWeek;

  /// Body parts to cover each week.
  final List<MuscleGroup> groups;

  /// Minimum hours before the same body part is trained again.
  final int recoveryHours;

  /// Weekdays (DateTime.monday..sunday) the user cannot train on.
  final List<int> blockedWeekdays;

  const TrainingPlan({
    this.sessionsPerWeek = 3,
    this.groups = const [MuscleGroup.chest, MuscleGroup.back, MuscleGroup.legs],
    this.recoveryHours = 48,
    this.blockedWeekdays = const [],
  });

  TrainingPlan copyWith({
    int? sessionsPerWeek,
    List<MuscleGroup>? groups,
    int? recoveryHours,
    List<int>? blockedWeekdays,
  }) => TrainingPlan(
    sessionsPerWeek: sessionsPerWeek ?? this.sessionsPerWeek,
    groups: groups ?? this.groups,
    recoveryHours: recoveryHours ?? this.recoveryHours,
    blockedWeekdays: blockedWeekdays ?? this.blockedWeekdays,
  );

  Map<String, dynamic> toJson() => {
    'sessionsPerWeek': sessionsPerWeek,
    'groups': [for (final g in groups) g.name],
    'recoveryHours': recoveryHours,
    'blockedWeekdays': blockedWeekdays,
  };

  factory TrainingPlan.fromJson(Map<String, dynamic> j) {
    final groups = <MuscleGroup>[
      for (final n in (j['groups'] as List? ?? const []))
        if (_groupByName(n) != null) _groupByName(n)!,
    ];
    return TrainingPlan(
      sessionsPerWeek: ((j['sessionsPerWeek'] as num?)?.toInt() ?? 3).clamp(
        1,
        7,
      ),
      groups: groups.isEmpty ? const [MuscleGroup.chest] : groups,
      recoveryHours: ((j['recoveryHours'] as num?)?.toInt() ?? 48).clamp(
        24,
        120,
      ),
      blockedWeekdays: [
        for (final d in (j['blockedWeekdays'] as List? ?? const []))
          if (d is num && d >= 1 && d <= 7) d.toInt(),
      ],
    );
  }
}

/// One proposed training day.
class PlannedDay {
  final DateTime date; // year-month-day only
  final List<MuscleGroup> groups;
  const PlannedDay(this.date, this.groups);

  Map<String, dynamic> toJson() => {
    'd': _ymd(date),
    'g': [for (final g in groups) g.name],
  };

  static PlannedDay? tryParse(Object? o) {
    try {
      final j = Map<String, dynamic>.from(o as Map);
      final p = (j['d'] as String).split('-').map(int.parse).toList();
      final gs = <MuscleGroup>[
        for (final n in (j['g'] as List? ?? const []))
          if (_groupByName(n) != null) _groupByName(n)!,
      ];
      return PlannedDay(DateTime(p[0], p[1], p[2]), gs);
    } catch (_) {
      return null;
    }
  }
}

/// Moves the plan of [from] onto [to]. If [to] already has a plan the two
/// days swap, so nothing is lost. Returns null when [from] has no plan or
/// [from] == [to]. The result is sorted by date.
List<PlannedDay>? movePlannedDay(
  List<PlannedDay> days,
  DateTime from,
  DateTime to,
) {
  if (from == to) return null;
  final src = days.where((d) => d.date == from).firstOrNull;
  if (src == null) return null;
  final dst = days.where((d) => d.date == to).firstOrNull;
  final out = [
    for (final d in days)
      if (d.date != from && d.date != to) d,
    PlannedDay(to, src.groups),
    if (dst != null) PlannedDay(from, dst.groups),
  ];
  out.sort((a, b) => a.date.compareTo(b.date));
  return out;
}

enum GoalMode {
  cut('cut', '減量', 'Cut'),
  maintain('maintain', '維持', 'Maintain'),
  bulk('bulk', '増量', 'Bulk'),
  custom('custom', '自分で設定', 'Custom');

  const GoalMode(this.id, this.ja, this.en);
  final String id;
  final String ja;
  final String en;
  String label(bool isJa) => isJa ? ja : en;

  static GoalMode fromId(String? id) => GoalMode.values.firstWhere(
    (m) => m.id == id,
    orElse: () => GoalMode.custom,
  );
}

/// Daily nutrition target. Energy is derived from P/F/C (like logged meals).
class NutritionGoal {
  final GoalMode mode;
  final int protein; // g
  final int fat; // g
  final int carbs; // g
  const NutritionGoal({
    this.mode = GoalMode.custom,
    required this.protein,
    required this.fat,
    required this.carbs,
  });

  double get kcal =>
      kcalOf(protein.toDouble(), fat.toDouble(), carbs.toDouble());

  /// Share of energy each macro should provide (0..1).
  ({double p, double f, double c}) get energyShare {
    final total = kcal;
    if (total <= 0) return (p: 0, f: 0, c: 0);
    return (p: protein * 4 / total, f: fat * 9 / total, c: carbs * 4 / total);
  }

  Map<String, dynamic> toJson() => {
    'mode': mode.id,
    'protein': protein,
    'fat': fat,
    'carbs': carbs,
  };

  factory NutritionGoal.fromJson(Map<String, dynamic> j) => NutritionGoal(
    mode: GoalMode.fromId(j['mode'] as String?),
    protein: ((j['protein'] as num?)?.toInt() ?? 0).clamp(0, 1000),
    fat: ((j['fat'] as num?)?.toInt() ?? 0).clamp(0, 1000),
    carbs: ((j['carbs'] as num?)?.toInt() ?? 0).clamp(0, 2000),
  );
}
