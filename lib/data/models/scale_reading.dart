import 'package:flutter/foundation.dart';

/// Данные, снятые со скриншота весов (Xiaomi Home, Mi Fit и похожие).
///
/// Любое поле, кроме веса, может отсутствовать: приложение показывает только
/// то, что реально нашлось на картинке.
@immutable
class ScaleReading {
  const ScaleReading({
    required this.weightKg,
    this.bodyFatPct,
    this.muscleMassKg,
    this.bmrKcal,
    this.visceralFat,
    this.bodyWaterPct,
    this.note,
  });

  final double weightKg;
  final double? bodyFatPct;
  final double? muscleMassKg;
  final double? bmrKcal;
  final double? visceralFat;
  final double? bodyWaterPct;
  final String? note;

  bool get hasBodyComposition =>
      bodyFatPct != null || muscleMassKg != null || bmrKcal != null;

  ScaleReading copyWith({
    double? weightKg,
    double? bodyFatPct,
    double? muscleMassKg,
    double? bmrKcal,
    double? visceralFat,
    double? bodyWaterPct,
    String? note,
  }) {
    return ScaleReading(
      weightKg: weightKg ?? this.weightKg,
      bodyFatPct: bodyFatPct ?? this.bodyFatPct,
      muscleMassKg: muscleMassKg ?? this.muscleMassKg,
      bmrKcal: bmrKcal ?? this.bmrKcal,
      visceralFat: visceralFat ?? this.visceralFat,
      bodyWaterPct: bodyWaterPct ?? this.bodyWaterPct,
      note: note ?? this.note,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScaleReading &&
          other.weightKg == weightKg &&
          other.bodyFatPct == bodyFatPct &&
          other.muscleMassKg == muscleMassKg &&
          other.bmrKcal == bmrKcal &&
          other.visceralFat == visceralFat &&
          other.bodyWaterPct == bodyWaterPct &&
          other.note == note;

  @override
  int get hashCode => Object.hash(
    weightKg,
    bodyFatPct,
    muscleMassKg,
    bmrKcal,
    visceralFat,
    bodyWaterPct,
    note,
  );
}
