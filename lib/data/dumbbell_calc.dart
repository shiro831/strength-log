import 'models/taxonomy.dart';

/// Dumbbell weights offered, in DISPLAY units of [unit], split into pages
/// (page 0 = lighter, last page = heavier). Every page has the same size so
/// the picker never changes height when switching.
List<List<double>> dumbbellPages(WeightUnit unit) => unit == WeightUnit.kg
    ? const [
        [2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24],
        [26, 28, 30, 32, 34, 36, 38, 40, 45, 50, 55, 60],
      ]
    : const [
        [5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55, 60],
        [65, 70, 75, 80, 85, 90, 95, 100, 110, 120, 130, 140],
      ];

/// The page that contains [displayWeight], or the closest page when the weight
/// is not offered (e.g. 17.5 typed by hand, or a history prefill).
int dumbbellPageFor(double displayWeight, WeightUnit unit) {
  final pages = dumbbellPages(unit);
  for (var i = 0; i < pages.length; i++) {
    if (displayWeight <= pages[i].last + 0.001) return i;
  }
  return pages.length - 1;
}
