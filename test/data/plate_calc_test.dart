import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_app/data/models/taxonomy.dart';
import 'package:flutter_app/data/plate_calc.dart';

void main() {
  final kg = plateOptions(WeightUnit.kg);
  final lb = plateOptions(WeightUnit.lb);

  test('derivePlates kg', () {
    final l = derivePlates(100, 20, kg);
    expect(l.perSide, [25, 15]);
    expect(l.leftover, 0);
    expect(l.belowBar, false);
    expect(derivePlates(20, 20, kg).perSide, isEmpty);
    expect(derivePlates(62.5, 20, kg).perSide, [20, 1.25]);
  });

  test('below bar and leftover', () {
    expect(derivePlates(10, 20, kg).belowBar, true);
    final l = derivePlates(21, 20, kg);
    expect(l.perSide, isEmpty);
    expect(l.leftover, closeTo(0.5, 1e-9));
  });

  test('lb', () {
    final l = derivePlates(225, 45, lb);
    expect(l.perSide, [45, 45]);
    expect(derivePlates(135, 45, lb).perSide, [45]);
  });

  test('add/remove plate', () {
    expect(addPlate(20, 20, 25), 70);
    expect(addPlate(0, 20, 1.25), 22.5);
    expect(removePlate(70, 20, 25), 20);
    expect(removePlate(30, 20, 25), 20);
  });

  test('changeBar keeps plates', () {
    expect(changeBar(100, 20, 15, kg), 95);
    expect(changeBar(21, 20, 15, kg), 16);
  });

  test('effectiveBarKg', () {
    expect(effectiveBarKg(20, WeightUnit.kg), 20);
    expect(effectiveBarKg(15, WeightUnit.kg), 15);
    expect(effectiveBarKg(20, WeightUnit.lb), closeTo(displayToKg(45, WeightUnit.lb), 1e-9));
    expect(effectiveBarKg(displayToKg(35, WeightUnit.lb), WeightUnit.lb),
        closeTo(displayToKg(35, WeightUnit.lb), 1e-9));
  });
}
