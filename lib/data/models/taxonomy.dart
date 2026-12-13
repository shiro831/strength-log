import 'dart:math';

/// Muscle groups used for exercise tagging and weekly-volume stats.
enum Muscle {
  chest('chest', '胸', 'Chest'),
  back('back', '背中', 'Back'),
  shoulders('shoulders', '肩', 'Shoulders'),
  biceps('biceps', '上腕二頭筋', 'Biceps'),
  triceps('triceps', '上腕三頭筋', 'Triceps'),
  forearms('forearms', '前腕', 'Forearms'),
  quads('quads', '大腿四頭筋', 'Quads'),
  hamstrings('hamstrings', 'ハムストリングス', 'Hamstrings'),
  glutes('glutes', '臀部', 'Glutes'),
  calves('calves', 'ふくらはぎ', 'Calves'),
  abs('abs', '腹筋', 'Abs');

  const Muscle(this.id, this.ja, this.en);
  final String id;
  final String ja;
  final String en;

  static Muscle fromId(String id) =>
      Muscle.values.firstWhere((m) => m.id == id, orElse: () => Muscle.chest);
}

enum Equipment {
  barbell('barbell', 'バーベル', 'Barbell'),
  dumbbell('dumbbell', 'ダンベル', 'Dumbbell'),
  machine('machine', 'マシン', 'Machine'),
  cable('cable', 'ケーブル', 'Cable'),
  bodyweight('bodyweight', '自重', 'Bodyweight');

  const Equipment(this.id, this.ja, this.en);
  final String id;
  final String ja;
  final String en;

  static Equipment fromId(String id) => Equipment.values.firstWhere(
    (e) => e.id == id,
    orElse: () => Equipment.barbell,
  );
}

/// Weight display unit. Storage is ALWAYS kilograms.
enum WeightUnit {
  kg('kg'),
  lb('lb');

  const WeightUnit(this.label);
  final String label;

  static WeightUnit fromId(String id) => WeightUnit.values.firstWhere(
    (u) => u.name == id,
    orElse: () => WeightUnit.kg,
  );
}

const double kKgPerLb = 0.45359237;

double kgToDisplay(double kg, WeightUnit unit) =>
    unit == WeightUnit.kg ? kg : kg / kKgPerLb;

double displayToKg(double value, WeightUnit unit) =>
    unit == WeightUnit.kg ? value : value * kKgPerLb;

/// Generates a collision-resistant id without extra packages.
String newId() {
  final rnd = Random.secure();
  final t = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final r = List.generate(6, (_) => rnd.nextInt(36).toRadixString(36)).join();
  return '$t$r';
}

DateTime parseDate(Object? v, {DateTime? fallback}) {
  if (v is String) {
    final d = DateTime.tryParse(v);
    if (d != null) return d;
  }
  return fallback ?? DateTime.fromMillisecondsSinceEpoch(0);
}
