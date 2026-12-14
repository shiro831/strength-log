import 'taxonomy.dart';

/// A library exercise (built-in or custom). Sessions reference it by [id].
class ExerciseDef {
  final String id;
  final String nameJa;
  final String nameEn;
  final List<String> aliases;
  final Muscle primary;
  final List<Muscle> secondary;
  final Equipment equipment;
  final int defaultRestSec;
  final bool isCustom;

  const ExerciseDef({
    required this.id,
    required this.nameJa,
    required this.nameEn,
    this.aliases = const [],
    required this.primary,
    this.secondary = const [],
    required this.equipment,
    this.defaultRestSec = 90,
    this.isCustom = false,
  });

  /// True when the lift is bodyweight-based (weight = added load, may be
  /// 0 or negative for assisted variants).
  bool get isBodyweight => equipment == Equipment.bodyweight;

  String name(bool ja) => ja ? nameJa : nameEn;

  /// Case-insensitive match against names and aliases (both languages).
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return nameJa.toLowerCase().contains(q) ||
        nameEn.toLowerCase().contains(q) ||
        aliases.any((a) => a.toLowerCase().contains(q));
  }

  ExerciseDef copyWith({
    int? defaultRestSec,
    String? nameJa,
    String? nameEn,
    Muscle? primary,
    List<Muscle>? secondary,
    Equipment? equipment,
  }) => ExerciseDef(
    id: id,
    nameJa: nameJa ?? this.nameJa,
    nameEn: nameEn ?? this.nameEn,
    aliases: aliases,
    primary: primary ?? this.primary,
    secondary: secondary ?? this.secondary,
    equipment: equipment ?? this.equipment,
    defaultRestSec: defaultRestSec ?? this.defaultRestSec,
    isCustom: isCustom,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'nameJa': nameJa,
    'nameEn': nameEn,
    'aliases': aliases,
    'primary': primary.id,
    'secondary': secondary.map((m) => m.id).toList(),
    'equipment': equipment.id,
    'defaultRestSec': defaultRestSec,
    'isCustom': isCustom,
  };

  factory ExerciseDef.fromJson(Map<String, dynamic> j) => ExerciseDef(
    id: j['id'] as String,
    nameJa: (j['nameJa'] as String?) ?? (j['nameEn'] as String? ?? ''),
    nameEn: (j['nameEn'] as String?) ?? (j['nameJa'] as String? ?? ''),
    aliases: ((j['aliases'] as List?) ?? const []).cast<String>(),
    primary: Muscle.fromId(j['primary'] as String? ?? 'chest'),
    secondary: ((j['secondary'] as List?) ?? const [])
        .map((e) => Muscle.fromId(e as String))
        .toList(),
    equipment: Equipment.fromId(j['equipment'] as String? ?? 'barbell'),
    defaultRestSec: (j['defaultRestSec'] as num?)?.toInt() ?? 90,
    isCustom: (j['isCustom'] as bool?) ?? false,
  );
}
