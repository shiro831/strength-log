import 'models/taxonomy.dart';

/// Bar weights offered, in DISPLAY units of [unit].
List<double> barOptions(WeightUnit unit) =>
    unit == WeightUnit.kg ? const [20, 15, 10] : const [45, 35, 25];

/// Plates offered (per side), in DISPLAY units of [unit], heaviest first.
List<double> plateOptions(WeightUnit unit) => unit == WeightUnit.kg
    ? const [25, 20, 15, 10, 5, 2.5, 1.25]
    : const [45, 35, 25, 10, 5, 2.5];

/// The stored bar (kg) matched against the options of the current unit.
/// Falls back to the first option (the standard bar) when the stored value is
/// not offered in this unit, e.g. after switching kg <-> lb.
double effectiveBarKg(double storedKg, WeightUnit unit) {
  final stored = kgToDisplay(storedKg, unit);
  final opts = barOptions(unit);
  final hit = opts.where((o) => (o - stored).abs() < 0.06);
  return displayToKg(hit.isEmpty ? opts.first : hit.first, unit);
}

/// Rounds away floating point noise from kg <-> lb conversions.
double _clean(double v) => (v * 1000).round() / 1000;

class PlateLoad {
  const PlateLoad({
    required this.perSide,
    required this.leftover,
    required this.belowBar,
  });

  /// Plates on ONE side, heaviest first (display units).
  final List<double> perSide;

  /// Per-side weight that no available plate can make up (display units).
  final double leftover;

  /// The weight is lighter than the bar itself.
  final bool belowBar;

  double get perSideTotal => perSide.fold(0.0, (a, b) => a + b);
}

/// Works out which plates make up [weight] on a bar of [bar] (display units).
PlateLoad derivePlates(double weight, double bar, List<double> available) {
  if (weight < bar - 0.001) {
    return const PlateLoad(perSide: [], leftover: 0, belowBar: true);
  }
  var rem = _clean((weight - bar) / 2);
  final sorted = [...available]..sort((a, b) => b.compareTo(a));
  final out = <double>[];
  for (final p in sorted) {
    while (rem >= p - 0.005) {
      out.add(p);
      rem = _clean(rem - p);
    }
  }
  return PlateLoad(
    perSide: out,
    leftover: rem < 0.005 ? 0 : rem,
    belowBar: false,
  );
}

/// New total (display units) after adding one plate to each side.
double addPlate(double weight, double bar, double plate) {
  final base = weight < bar ? bar : weight;
  return _clean(base + 2 * plate);
}

/// New total (display units) after taking one plate off each side.
double removePlate(double weight, double bar, double plate) {
  final v = _clean(weight - 2 * plate);
  return v < bar ? bar : v;
}

/// Total after swapping the bar while keeping the plates that are loaded now.
double changeBar(
  double weight,
  double oldBar,
  double newBar,
  List<double> available,
) {
  final load = derivePlates(weight, oldBar, available);
  return _clean(newBar + 2 * load.perSideTotal + 2 * load.leftover);
}
