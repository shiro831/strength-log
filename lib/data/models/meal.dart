import 'taxonomy.dart';

/// Which meal of the day an entry belongs to.
enum MealSlot {
  breakfast('breakfast', '朝食', 'Breakfast'),
  lunch('lunch', '昼食', 'Lunch'),
  dinner('dinner', '夕食', 'Dinner'),
  snack('snack', '間食', 'Snack');

  const MealSlot(this.id, this.ja, this.en);
  final String id;
  final String ja;
  final String en;

  String label(bool isJa) => isJa ? ja : en;

  static MealSlot fromId(String? id) => MealSlot.values.firstWhere(
    (s) => s.id == id,
    orElse: () => MealSlot.snack,
  );

  /// A sensible default for the time of day.
  static MealSlot forHour(int hour) {
    if (hour < 10) return MealSlot.breakfast;
    if (hour < 15) return MealSlot.lunch;
    if (hour < 17) return MealSlot.snack;
    if (hour < 22) return MealSlot.dinner;
    return MealSlot.snack;
  }
}

/// Atwater factors: protein 4, fat 9, carbohydrate 4 kcal per gram.
double kcalOf(double protein, double fat, double carbs) =>
    protein * 4 + fat * 9 + carbs * 4;

/// One logged meal. Energy is derived from P/F/C so the three numbers and the
/// calories can never disagree.
class Meal {
  final String id;
  final DateTime date;
  final MealSlot slot;
  final String name;
  final double protein; // g
  final double fat; // g
  final double carbs; // g
  final String note;

  /// True when the numbers started as an AI estimate.
  final bool ai;

  const Meal({
    required this.id,
    required this.date,
    required this.slot,
    required this.name,
    required this.protein,
    required this.fat,
    required this.carbs,
    this.note = '',
    this.ai = false,
  });

  double get kcal => kcalOf(protein, fat, carbs);

  Meal copyWith({
    DateTime? date,
    MealSlot? slot,
    String? name,
    double? protein,
    double? fat,
    double? carbs,
    String? note,
    bool? ai,
  }) => Meal(
    id: id,
    date: date ?? this.date,
    slot: slot ?? this.slot,
    name: name ?? this.name,
    protein: protein ?? this.protein,
    fat: fat ?? this.fat,
    carbs: carbs ?? this.carbs,
    note: note ?? this.note,
    ai: ai ?? this.ai,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date.toIso8601String(),
    'slot': slot.id,
    'name': name,
    'protein': protein,
    'fat': fat,
    'carbs': carbs,
    'note': note,
    'ai': ai,
  };

  factory Meal.fromJson(Map<String, dynamic> j) => Meal(
    id: j['id'] as String,
    date: parseDate(j['date']),
    slot: MealSlot.fromId(j['slot'] as String?),
    name: (j['name'] as String?) ?? '',
    protein: (j['protein'] as num?)?.toDouble() ?? 0,
    fat: (j['fat'] as num?)?.toDouble() ?? 0,
    carbs: (j['carbs'] as num?)?.toDouble() ?? 0,
    note: (j['note'] as String?) ?? '',
    ai: (j['ai'] as bool?) ?? false,
  );
}

/// Sum of P/F/C over a set of meals.
class MacroTotals {
  final double protein;
  final double fat;
  final double carbs;
  const MacroTotals(this.protein, this.fat, this.carbs);

  factory MacroTotals.of(Iterable<Meal> meals) {
    var p = 0.0, f = 0.0, c = 0.0;
    for (final m in meals) {
      p += m.protein;
      f += m.fat;
      c += m.carbs;
    }
    return MacroTotals(p, f, c);
  }

  double get kcal => kcalOf(protein, fat, carbs);

  /// Share of energy from each macro (0..1); all zero when nothing is logged.
  ({double p, double f, double c}) get energyShare {
    final total = kcal;
    if (total <= 0) return (p: 0, f: 0, c: 0);
    return (p: protein * 4 / total, f: fat * 9 / total, c: carbs * 4 / total);
  }
}

/// "12.3" / "12" - one decimal at most, no trailing ".0".
String formatGrams(double g) {
  final r = (g * 10).round() / 10;
  return r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toStringAsFixed(1);
}
