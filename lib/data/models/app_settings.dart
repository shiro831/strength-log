import 'energy_profile.dart';
import 'taxonomy.dart';

class AppSettings {
  final WeightUnit unit;
  final String language; // 'ja' | 'en'
  final int defaultRestSec;

  /// Bar used by the plate loader, stored in kg.
  final double barKg;

  /// Home-screen companion: 'cat' | 'dog'.
  final String companion;

  /// Body data for the energy-expenditure estimate (all optional).
  final String? sex; // 'male' | 'female'
  final int? age;
  final double? heightCm;
  final String activity; // ActivityLevel id

  const AppSettings({
    this.unit = WeightUnit.kg,
    this.language = 'ja',
    this.defaultRestSec = 90,
    this.barKg = 20,
    this.companion = 'cat',
    this.sex,
    this.age,
    this.heightCm,
    this.activity = 'desk',
  });

  bool get isJa => language == 'ja';

  /// Null until sex, age and height are all set.
  EnergyProfile? get energyProfile {
    final sx = Sex.fromId(sex);
    final a = age;
    final h = heightCm;
    if (sx == null || a == null || h == null) return null;
    return EnergyProfile(
      sex: sx,
      age: a,
      heightCm: h,
      activity: ActivityLevel.fromId(activity),
    );
  }

  AppSettings copyWith({
    WeightUnit? unit,
    String? language,
    int? defaultRestSec,
    double? barKg,
    String? companion,
    String? sex,
    int? age,
    double? heightCm,
    String? activity,
  }) => AppSettings(
    unit: unit ?? this.unit,
    language: language ?? this.language,
    defaultRestSec: defaultRestSec ?? this.defaultRestSec,
    barKg: barKg ?? this.barKg,
    companion: companion ?? this.companion,
    sex: sex ?? this.sex,
    age: age ?? this.age,
    heightCm: heightCm ?? this.heightCm,
    activity: activity ?? this.activity,
  );

  Map<String, dynamic> toJson() => {
    'unit': unit.name,
    'language': language,
    'defaultRestSec': defaultRestSec,
    'barKg': barKg,
    'companion': companion,
    'sex': sex,
    'age': age,
    'heightCm': heightCm,
    'activity': activity,
  };

  /// Unknown keys are ignored, so settings saved by earlier builds (which also
  /// stored restNotification / restSound / restVibration) still load.
  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
    unit: WeightUnit.fromId(j['unit'] as String? ?? 'kg'),
    language: (j['language'] as String?) ?? 'ja',
    defaultRestSec: (j['defaultRestSec'] as num?)?.toInt() ?? 90,
    barKg: (j['barKg'] as num?)?.toDouble() ?? 20,
    companion: (j['companion'] as String?) == 'dog' ? 'dog' : 'cat',
    sex: Sex.fromId(j['sex'] as String?)?.id,
    age: (j['age'] as num?)?.toInt(),
    heightCm: (j['heightCm'] as num?)?.toDouble(),
    activity: ActivityLevel.fromId(j['activity'] as String?).id,
  );
}
