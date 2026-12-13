import 'taxonomy.dart';

class BodyWeightEntry {
  final String id;
  final DateTime date;
  final double kg;
  final double? bodyFatPercent;

  const BodyWeightEntry({
    required this.id,
    required this.date,
    required this.kg,
    this.bodyFatPercent,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date.toIso8601String(),
    'kg': kg,
    'bodyFatPercent': bodyFatPercent,
  };

  factory BodyWeightEntry.fromJson(Map<String, dynamic> j) => BodyWeightEntry(
    id: j['id'] as String,
    date: parseDate(j['date']),
    kg: (j['kg'] as num?)?.toDouble() ?? 0,
    bodyFatPercent: (j['bodyFatPercent'] as num?)?.toDouble(),
  );
}
