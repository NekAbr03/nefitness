import 'package:flutter/foundation.dart';

import 'enums.dart';
import 'nutrition_facts.dart';

/// Суммы КБЖУ за один день с разбивкой по приёмам пищи.
@immutable
class DailyNutritionTotals {
  const DailyNutritionTotals({
    required this.day,
    required this.totals,
    required this.byMeal,
    required this.entryCount,
  });

  factory DailyNutritionTotals.empty(String day) => DailyNutritionTotals(
    day: day,
    totals: NutritionFacts.zero,
    byMeal: const {},
    entryCount: 0,
  );

  final String day;
  final NutritionFacts totals;
  final Map<MealType, NutritionFacts> byMeal;
  final int entryCount;

  bool get isEmpty => entryCount == 0;

  NutritionFacts forMeal(MealType meal) => byMeal[meal] ?? NutritionFacts.zero;

  /// Доля калорий от цели; 0 при нулевой цели и без деления на ноль.
  double kcalProgress(int targetKcal) {
    if (targetKcal <= 0) return 0;
    return totals.kcal / targetKcal;
  }

  /// Сколько белка ещё осталось до нормы.
  double remainingProtein(double proteinTargetG) {
    final left = proteinTargetG - totals.proteinG;
    return left < 0 ? 0 : left;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailyNutritionTotals &&
          other.day == day &&
          other.totals == totals &&
          other.entryCount == entryCount &&
          mapEquals(other.byMeal, byMeal);

  @override
  int get hashCode => Object.hash(
    day,
    totals,
    entryCount,
    Object.hashAllUnordered(byMeal.entries),
  );
}
