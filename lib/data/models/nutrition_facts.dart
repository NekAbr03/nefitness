import 'package:flutter/foundation.dart';

/// Пищевая ценность порции: килокалории и макронутриенты в граммах.
///
/// Используется и для «на 100 г» в библиотеке продуктов, и для фактической
/// порции в дневнике. Арифметика нужна для сумм за день и для пересчёта
/// граммовки при редактировании распознанного блюда.
@immutable
class NutritionFacts {
  const NutritionFacts({
    this.kcal = 0,
    this.proteinG = 0,
    this.fatG = 0,
    this.carbsG = 0,
    this.fiberG = 0,
  });

  static const NutritionFacts zero = NutritionFacts();

  final double kcal;
  final double proteinG;
  final double fatG;
  final double carbsG;
  final double fiberG;

  bool get isEmpty =>
      kcal == 0 && proteinG == 0 && fatG == 0 && carbsG == 0 && fiberG == 0;

  /// Энергия, посчитанная по макросам (4/9/4 ккал на грамм).
  double get macroKcal => proteinG * 4 + fatG * 9 + carbsG * 4;

  /// Пересчёт порции: `per100.scaled(0.75)` — это 75 г от «на 100 г».
  NutritionFacts scaled(double factor) {
    if (factor == 1) return this;
    return NutritionFacts(
      kcal: kcal * factor,
      proteinG: proteinG * factor,
      fatG: fatG * factor,
      carbsG: carbsG * factor,
      fiberG: fiberG * factor,
    );
  }

  NutritionFacts operator +(NutritionFacts other) => NutritionFacts(
    kcal: kcal + other.kcal,
    proteinG: proteinG + other.proteinG,
    fatG: fatG + other.fatG,
    carbsG: carbsG + other.carbsG,
    fiberG: fiberG + other.fiberG,
  );

  /// Вычитание с защитой от отрицательных значений (например, «осталось
  /// до цели» не должно уходить в минус).
  NutritionFacts operator -(NutritionFacts other) => NutritionFacts(
    kcal: _clampZero(kcal - other.kcal),
    proteinG: _clampZero(proteinG - other.proteinG),
    fatG: _clampZero(fatG - other.fatG),
    carbsG: _clampZero(carbsG - other.carbsG),
    fiberG: _clampZero(fiberG - other.fiberG),
  );

  static double _clampZero(double value) => value < 0 ? 0 : value;

  static double _round(double value) => (value * 10).roundToDouble() / 10;

  NutritionFacts get rounded => NutritionFacts(
    kcal: _round(kcal),
    proteinG: _round(proteinG),
    fatG: _round(fatG),
    carbsG: _round(carbsG),
    fiberG: _round(fiberG),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NutritionFacts &&
          other.kcal == kcal &&
          other.proteinG == proteinG &&
          other.fatG == fatG &&
          other.carbsG == carbsG &&
          other.fiberG == fiberG;

  @override
  int get hashCode => Object.hash(kcal, proteinG, fatG, carbsG, fiberG);

  @override
  String toString() =>
      'NutritionFacts(kcal: ${kcal.toStringAsFixed(0)}, p: ${proteinG.toStringAsFixed(1)}, '
      'f: ${fatG.toStringAsFixed(1)}, c: ${carbsG.toStringAsFixed(1)})';
}
