import 'taxonomy.dart';

class RoutineItem {
  final String exerciseId;
  final int targetSets;
  final int repsMin;
  final int repsMax;
  final int restSec;

  const RoutineItem({
    required this.exerciseId,
    this.targetSets = 3,
    this.repsMin = 8,
    this.repsMax = 12,
    this.restSec = 90,
  });

  RoutineItem copyWith({
    int? targetSets,
    int? repsMin,
    int? repsMax,
    int? restSec,
  }) => RoutineItem(
    exerciseId: exerciseId,
    targetSets: targetSets ?? this.targetSets,
    repsMin: repsMin ?? this.repsMin,
    repsMax: repsMax ?? this.repsMax,
    restSec: restSec ?? this.restSec,
  );

  Map<String, dynamic> toJson() => {
    'exerciseId': exerciseId,
    'targetSets': targetSets,
    'repsMin': repsMin,
    'repsMax': repsMax,
    'restSec': restSec,
  };

  factory RoutineItem.fromJson(Map<String, dynamic> j) => RoutineItem(
    exerciseId: j['exerciseId'] as String,
    targetSets: (j['targetSets'] as num?)?.toInt() ?? 3,
    repsMin: (j['repsMin'] as num?)?.toInt() ?? 8,
    repsMax: (j['repsMax'] as num?)?.toInt() ?? 12,
    restSec: (j['restSec'] as num?)?.toInt() ?? 90,
  );
}

class Routine {
  final String id;
  final String name;
  final List<RoutineItem> items; // order = list order
  final DateTime updatedAt;

  const Routine({
    required this.id,
    required this.name,
    this.items = const [],
    required this.updatedAt,
  });

  Routine copyWith({String? name, List<RoutineItem>? items}) => Routine(
    id: id,
    name: name ?? this.name,
    items: items ?? this.items,
    updatedAt: DateTime.now(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'updatedAt': updatedAt.toIso8601String(),
    'items': items.map((i) => i.toJson()).toList(),
  };

  factory Routine.fromJson(Map<String, dynamic> j) => Routine(
    id: j['id'] as String,
    name: (j['name'] as String?) ?? '',
    updatedAt: parseDate(j['updatedAt']),
    items: ((j['items'] as List?) ?? const [])
        .map((e) => RoutineItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
  );
}
