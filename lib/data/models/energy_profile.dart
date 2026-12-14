enum Sex {
  male('male', '男性', 'Male'),
  female('female', '女性', 'Female');

  const Sex(this.id, this.ja, this.en);
  final String id;
  final String ja;
  final String en;

  static Sex? fromId(String? id) {
    for (final s in Sex.values) {
      if (s.id == id) return s;
    }
    return null;
  }
}

/// Everyday activity OUTSIDE of training. Training is added separately per
/// session, so these factors are deliberately low.
enum ActivityLevel {
  desk('desk', 1.2, '座り仕事が中心', 'Mostly sitting'),
  light('light', 1.375, '立ち仕事・よく歩く', 'On my feet / walking'),
  active('active', 1.55, '体を使う仕事', 'Physical job');

  const ActivityLevel(this.id, this.factor, this.ja, this.en);
  final String id;
  final double factor;
  final String ja;
  final String en;

  static ActivityLevel fromId(String? id) => ActivityLevel.values.firstWhere(
    (a) => a.id == id,
    orElse: () => ActivityLevel.desk,
  );
}

/// What the energy-expenditure estimate needs about the person.
class EnergyProfile {
  final Sex sex;
  final int age;
  final double heightCm;
  final ActivityLevel activity;
  const EnergyProfile({
    required this.sex,
    required this.age,
    required this.heightCm,
    this.activity = ActivityLevel.desk,
  });
}
