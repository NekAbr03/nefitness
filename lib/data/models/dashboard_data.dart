import 'package:flutter/foundation.dart';

import 'daily_nutrition_totals.dart';
import 'health_day.dart';
import 'measurement.dart';
import 'nutrition_facts.dart';
import 'user_profile.dart';

/// Состояние синхронизации с Health Connect для карточки на дашборде.
enum HealthSyncStatus {
  /// Health Connect недоступен (не установлен или не Android).
  unavailable,

  /// Приложение не получило разрешения на чтение.
  permissionDenied,

  /// Данные получены и записаны в локальную базу.
  synced,

  /// Синхронизация упала (например, Health Connect закрылся во время чтения).
  error,
}

/// Всё, что нужно экрану «Сегодня», одним неизменяемым объектом.
@immutable
class DashboardData {
  const DashboardData({
    required this.day,
    required this.profile,
    required this.latestMeasurement,
    required this.totals,
    required this.health,
    required this.healthStatus,
    required this.bmr,
    required this.expenditure,
    required this.expenditureUsesHealth,
    required this.calorieTarget,
    required this.deficit,
    required this.inDeficitCorridor,
    required this.proteinTargetG,
  });

  final String day;
  final UserProfile profile;
  final Measurement? latestMeasurement;
  final DailyNutritionTotals totals;
  final HealthDay? health;
  final HealthSyncStatus healthStatus;

  /// BMR из замера или рассчитанный по формуле; null, если нет веса.
  final double? bmr;

  /// Общий расход за день; null, если неизвестен BMR.
  final double? expenditure;

  /// true — расход = BMR + активные калории Health Connect,
  /// false — оценка BMR × коэффициент активности.
  final bool expenditureUsesHealth;

  /// Цель по калориям (расход − целевой дефицит); null без расхода.
  final int? calorieTarget;

  /// Фактический дефицит (расход − съедено). Отрицательный — профицит.
  final double? deficit;

  final bool inDeficitCorridor;
  final double? proteinTargetG;

  NutritionFacts get eaten => totals.totals;

  double get eatenKcal => totals.totals.kcal;

  /// Сколько калорий ещё можно съесть, чтобы попасть в цель.
  double? get remainingKcal {
    final target = calorieTarget;
    if (target == null) return null;
    return target - eatenKcal;
  }

  double get proteinProgress {
    final target = proteinTargetG;
    if (target == null || target <= 0) return 0;
    return (eaten.proteinG / target).clamp(0, 1.5);
  }

  double get fatTargetG {
    final target = calorieTarget;
    if (target == null || target <= 0) return 0;
    return target * 0.27 / 9;
  }

  double get carbsTargetG {
    final target = calorieTarget;
    final protein = proteinTargetG;
    if (target == null || target <= 0) return 0;
    final fatKcal = target * 0.27;
    final proteinKcal = (protein ?? 0) * 4;
    final carbsKcal = target - fatKcal - proteinKcal;
    return carbsKcal <= 0 ? 0 : carbsKcal / 4;
  }

  /// true, если данных о весе нет и дашборд просит его указать.
  bool get needsWeight => latestMeasurement == null;

  /// Ориентир по воде: 30 мл на кг веса, но не меньше 1,5 и не больше 4 л.
  int get waterGoalMl {
    final weight = latestMeasurement?.weightKg;
    if (weight == null || weight <= 0) return 2000;
    return (weight * 30).round().clamp(1500, 4000).toInt();
  }
}
