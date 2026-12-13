import 'taxonomy.dart';

class AppSettings {
  final WeightUnit unit;
  final String language; // 'ja' | 'en'
  final int defaultRestSec;

  const AppSettings({
    this.unit = WeightUnit.kg,
    this.language = 'ja',
    this.defaultRestSec = 90,
  });

  bool get isJa => language == 'ja';

  AppSettings copyWith({
    WeightUnit? unit,
    String? language,
    int? defaultRestSec,
  }) => AppSettings(
    unit: unit ?? this.unit,
    language: language ?? this.language,
    defaultRestSec: defaultRestSec ?? this.defaultRestSec,
  );

  Map<String, dynamic> toJson() => {
    'unit': unit.name,
    'language': language,
    'defaultRestSec': defaultRestSec,
  };

  /// Unknown keys are ignored, so settings saved by earlier builds (which also
  /// stored restNotification / restSound / restVibration) still load.
  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
    unit: WeightUnit.fromId(j['unit'] as String? ?? 'kg'),
    language: (j['language'] as String?) ?? 'ja',
    defaultRestSec: (j['defaultRestSec'] as num?)?.toInt() ?? 90,
  );
}
