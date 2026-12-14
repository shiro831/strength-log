import 'models/taxonomy.dart';

/// Dumbbell weights offered, in DISPLAY units of [unit], lightest first.
List<double> dumbbellWeights(WeightUnit unit) => unit == WeightUnit.kg
    ? const [
        2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, //
        26, 28, 30, 32, 34, 36, 38, 40, 45, 50, 55, 60,
      ]
    : const [
        5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55, 60, //
        65, 70, 75, 80, 85, 90, 95, 100, 110, 120, 130, 140,
      ];

/// Index of [displayWeight] in [dumbbellWeights], or -1 when it is not offered
/// (e.g. 17.5 typed by hand).
int dumbbellIndexOf(double displayWeight, WeightUnit unit) {
  final list = dumbbellWeights(unit);
  for (var i = 0; i < list.length; i++) {
    if ((list[i] - displayWeight).abs() < 0.01) return i;
  }
  return -1;
}
