import 'meal.dart';

/// A "typical meal" the user can log with one tap.
///
/// [slot] null means "decide by the time of day when it is logged".
class MealPreset {
  final String id;
  final String name;
  final MealSlot? slot;
  final double protein; // g
  final double fat; // g
  final double carbs; // g

  const MealPreset({
    required this.id,
    required this.name,
    this.slot,
    required this.protein,
    required this.fat,
    required this.carbs,
  });

  double get kcal => kcalOf(protein, fat, carbs);

  MealPreset copyWith({
    String? name,
    MealSlot? slot,
    bool clearSlot = false,
    double? protein,
    double? fat,
    double? carbs,
  }) => MealPreset(
    id: id,
    name: name ?? this.name,
    slot: clearSlot ? null : (slot ?? this.slot),
    protein: protein ?? this.protein,
    fat: fat ?? this.fat,
    carbs: carbs ?? this.carbs,
  );

  /// The meal this preset produces on [day]. Today uses the current time for
  /// presets without a fixed slot; other days use the slot's usual hour.
  Meal toMeal({
    required String mealId,
    required DateTime day,
    required DateTime now,
    required bool isToday,
  }) {
    final s = slot ?? MealSlot.forHour(now.hour);
    final DateTime when;
    if (isToday && slot == null) {
      when = DateTime(day.year, day.month, day.day, now.hour, now.minute);
    } else {
      final h = switch (s) {
        MealSlot.breakfast => 8,
        MealSlot.lunch => 12,
        MealSlot.snack => 15,
        MealSlot.dinner => 19,
      };
      when = DateTime(day.year, day.month, day.day, h);
    }
    return Meal(
      id: mealId,
      date: when,
      slot: s,
      name: name,
      protein: protein,
      fat: fat,
      carbs: carbs,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (slot != null) 'slot': slot!.id,
    'protein': protein,
    'fat': fat,
    'carbs': carbs,
  };

  factory MealPreset.fromJson(Map<String, dynamic> j) => MealPreset(
    id: j['id'] as String,
    name: (j['name'] as String?) ?? '',
    slot: j['slot'] == null ? null : MealSlot.fromId(j['slot'] as String?),
    protein: (j['protein'] as num?)?.toDouble() ?? 0,
    fat: (j['fat'] as num?)?.toDouble() ?? 0,
    carbs: (j['carbs'] as num?)?.toDouble() ?? 0,
  );
}

/// Starting suggestions, used only until the user changes the list. Rough
/// values; the user is expected to edit them.
List<MealPreset> defaultMealPresets(bool isJa) => [
  MealPreset(
    id: 'preset_protein',
    name: isJa ? 'プロテイン' : 'Protein shake',
    protein: 20,
    fat: 1.5,
    carbs: 3,
  ),
  MealPreset(
    id: 'preset_rice',
    name: isJa ? 'ご飯 150g' : 'Rice 150 g',
    protein: 3.8,
    fat: 0.5,
    carbs: 55,
  ),
  MealPreset(
    id: 'preset_egg',
    name: isJa ? '卵 1個' : 'Egg',
    protein: 6.2,
    fat: 5.2,
    carbs: 0.2,
  ),
  MealPreset(
    id: 'preset_chicken',
    name: isJa ? '鶏むね肉 100g' : 'Chicken breast 100 g',
    protein: 23,
    fat: 2,
    carbs: 0,
  ),
  MealPreset(
    id: 'preset_banana',
    name: isJa ? 'バナナ 1本' : 'Banana',
    slot: MealSlot.snack,
    protein: 1,
    fat: 0.2,
    carbs: 22,
  ),
];
