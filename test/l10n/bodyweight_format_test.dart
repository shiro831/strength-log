import 'package:flutter_app/data/models/taxonomy.dart';
import 'package:flutter_app/l10n/format.dart';
import 'package:flutter_app/l10n/strings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('bodyweight loads read BW, BW+15, BW-10', () {
    expect(formatBodyweight(0, WeightUnit.kg), 'BW');
    expect(formatBodyweight(15, WeightUnit.kg), 'BW+15');
    expect(formatBodyweight(-10, WeightUnit.kg), 'BW-10');
    expect(formatBodyweight(2.5, WeightUnit.kg), 'BW+2.5');
    expect(formatBodyweight(-0.001, WeightUnit.kg), 'BW');
  });

  test('bodyweight display follows the unit setting (stored in kg)', () {
    final lb = displayToKg(20, WeightUnit.lb);
    expect(formatBodyweight(lb, WeightUnit.lb), 'BW+20');
    expect(formatBodyweight(-lb, WeightUnit.lb), 'BW-20');
  });

  test('set line uses BW format only for bodyweight lifts', () {
    expect(formatSetLine(15, 8, WeightUnit.kg, bodyweight: true), 'BW+15 × 8');
    expect(formatSetLine(0, 10, WeightUnit.kg, bodyweight: true), '10回');
    expect(
      formatSetLine(0, 10, WeightUnit.kg, bodyweight: true, ja: false),
      '10 reps',
    );
    expect(formatSetLine(60, 5, WeightUnit.kg), '60 kg × 5');
  });
}
