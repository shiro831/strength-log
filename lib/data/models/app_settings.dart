import 'taxonomy.dart';

class AppSettings {
  final WeightUnit unit;
  final String language; // 'ja' | 'en'
  final int defaultRestSec;
  final bool restNotification;
  final bool restSound;
  final bool restVibration;

  const AppSettings({
    this.unit = WeightUnit.kg,
    this.language = 'ja',
    this.defaultRestSec = 90,
    this.restNotification = true,
    this.restSound = true,
    this.restVibration = true,
  });

  bool get isJa => language == 'ja';

  AppSettings copyWith({
    WeightUnit? unit,
    String? language,
    int? defaultRestSec,
    bool? restNotification,
    bool? restSound,
    bool? restVibration,
  }) => AppSettings(
    unit: unit ?? this.unit,
    language: language ?? this.language,
    defaultRestSec: defaultRestSec ?? this.defaultRestSec,
    restNotification: restNotification ?? this.restNotification,
    restSound: restSound ?? this.restSound,
    restVibration: restVibration ?? this.restVibration,
  );

  Map<String, dynamic> toJson() => {
    'unit': unit.name,
    'language': language,
    'defaultRestSec': defaultRestSec,
    'restNotification': restNotification,
    'restSound': restSound,
    'restVibration': restVibration,
  };

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
    unit: WeightUnit.fromId(j['unit'] as String? ?? 'kg'),
    language: (j['language'] as String?) ?? 'ja',
    defaultRestSec: (j['defaultRestSec'] as num?)?.toInt() ?? 90,
    restNotification: (j['restNotification'] as bool?) ?? true,
    restSound: (j['restSound'] as bool?) ?? true,
    restVibration: (j['restVibration'] as bool?) ?? true,
  );
}
