import 'package:flutter/foundation.dart';

import '../../core/day_key.dart';
import 'enums.dart';
import 'map_codec.dart';

/// Один замер тела: вес, процент жира, мышечная масса, BMR с умных весов.
@immutable
class Measurement {
  const Measurement._({
    this.id,
    required this.measuredAt,
    required this.day,
    required this.weightKg,
    this.bodyFatPct,
    this.muscleMassKg,
    this.bmrKcal,
    required this.source,
    this.note,
    required this.createdAt,
  });

  /// Создаёт замер, вычисляя ключ дня из [measuredAt].
  factory Measurement.at({
    int? id,
    required DateTime measuredAt,
    required double weightKg,
    double? bodyFatPct,
    double? muscleMassKg,
    double? bmrKcal,
    MeasurementSource source = MeasurementSource.manual,
    String? note,
    DateTime? createdAt,
  }) {
    return Measurement._(
      id: id,
      measuredAt: measuredAt,
      day: dayKey(measuredAt),
      weightKg: weightKg,
      bodyFatPct: bodyFatPct,
      muscleMassKg: muscleMassKg,
      bmrKcal: bmrKcal,
      source: source,
      note: note,
      createdAt: createdAt ?? measuredAt,
    );
  }

  final int? id;
  final DateTime measuredAt;

  /// Ключ дня `yyyy-MM-dd`; заполняется фабрикой [Measurement.at] и из БД.
  final String day;

  final double weightKg;
  final double? bodyFatPct;
  final double? muscleMassKg;
  final double? bmrKcal;
  final MeasurementSource source;
  final String? note;
  final DateTime createdAt;

  /// Сухая масса тела, если известен процент жира.
  double? get leanMassKg {
    final fat = bodyFatPct;
    if (fat == null) return null;
    return weightKg * (1 - fat / 100);
  }

  /// Жировая масса, если известен процент жира.
  double? get fatMassKg {
    final fat = bodyFatPct;
    if (fat == null) return null;
    return weightKg * fat / 100;
  }

  static const Object _unset = Object();

  Measurement copyWith({
    int? id,
    DateTime? measuredAt,
    double? weightKg,
    Object? bodyFatPct = _unset,
    Object? muscleMassKg = _unset,
    Object? bmrKcal = _unset,
    MeasurementSource? source,
    Object? note = _unset,
    DateTime? createdAt,
  }) {
    final nextMeasuredAt = measuredAt ?? this.measuredAt;
    return Measurement._(
      id: id ?? this.id,
      measuredAt: nextMeasuredAt,
      day: dayKey(nextMeasuredAt),
      weightKg: weightKg ?? this.weightKg,
      bodyFatPct: identical(bodyFatPct, _unset)
          ? this.bodyFatPct
          : asDoubleOrNull(bodyFatPct),
      muscleMassKg: identical(muscleMassKg, _unset)
          ? this.muscleMassKg
          : asDoubleOrNull(muscleMassKg),
      bmrKcal: identical(bmrKcal, _unset)
          ? this.bmrKcal
          : asDoubleOrNull(bmrKcal),
      source: source ?? this.source,
      note: identical(note, _unset) ? this.note : note as String?,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap({bool includeId = false}) => {
    if (includeId && id != null) 'id': id,
    'day': day,
    'measured_at': dateToMs(measuredAt),
    'weight_kg': weightKg,
    'body_fat_pct': bodyFatPct,
    'muscle_mass_kg': muscleMassKg,
    'bmr_kcal': bmrKcal,
    'source': source.code,
    'note': note,
    'created_at': dateToMs(createdAt),
  };

  factory Measurement.fromMap(Map<String, Object?> map) {
    final measuredAt = dateFrom(map['measured_at']);
    return Measurement._(
      id: intOrNull(map['id']),
      measuredAt: measuredAt,
      day: stringOrNull(map['day']) ?? dayKey(measuredAt),
      weightKg: doubleOr(map['weight_kg']),
      bodyFatPct: doubleOrNull(map['body_fat_pct']),
      muscleMassKg: doubleOrNull(map['muscle_mass_kg']),
      bmrKcal: doubleOrNull(map['bmr_kcal']),
      source: MeasurementSource.fromCode(stringOrNull(map['source'])),
      note: stringOrNull(map['note']),
      createdAt: dateOrNull(map['created_at']) ?? measuredAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Measurement &&
          other.id == id &&
          other.measuredAt == measuredAt &&
          other.weightKg == weightKg &&
          other.bodyFatPct == bodyFatPct &&
          other.muscleMassKg == muscleMassKg &&
          other.bmrKcal == bmrKcal &&
          other.source == source &&
          other.note == note &&
          other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(
    id,
    measuredAt,
    weightKg,
    bodyFatPct,
    muscleMassKg,
    bmrKcal,
    source,
    note,
    createdAt,
  );
}
