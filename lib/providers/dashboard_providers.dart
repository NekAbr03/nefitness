import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/energy.dart';
import '../data/models/dashboard_data.dart';
import '../data/models/measurement.dart';
import '../data/services/health_service.dart';
import '../providers/app_providers.dart';
import '../providers/settings_providers.dart';

final healthServiceProvider = Provider<HealthService>((ref) => HealthService());

/// Синхронизация Health Connect за сегодня.
///
/// Возвращает статус, а не бросает исключение: отсутствие Health Connect или
/// запрет разрешений — нормальный сценарий, а не ошибка приложения.
final healthSyncProvider = FutureProvider<HealthSyncResult>((ref) async {
  final database = ref.watch(appDatabaseProvider);
  final day = ref.watch(selectedDayProvider);
  final service = ref.watch(healthServiceProvider);
  return service.syncDay(database, day);
});

/// Экран «Сегодня»: расход, дефицит, КБЖУ и данные часов.
final dashboardProvider = FutureProvider<DashboardData>((ref) async {
  final database = ref.watch(appDatabaseProvider);
  final day = ref.watch(selectedDayProvider);

  final sync = await ref.watch(healthSyncProvider.future);
  final profile = await ref.watch(profileControllerProvider.future);
  final measurement = await database.measurements.latest();
  final totals = await database.entries.totalsForDay(day);
  final health = sync.health ?? await database.health.forDay(day);

  final weightKg = measurement?.weightKg;
  final weight = weightKg == null || weightKg <= 0 ? null : weightKg;
  final now = DateTime.now();

  final bmr = weight == null
      ? null
      : EnergyCalculator.resolveBmr(
          sex: profile.sex,
          weightKg: weight,
          heightCm: profile.heightCm,
          age: profile.ageAt(now),
          bodyFatPct: measurement?.bodyFatPct,
          manualBmrKcal: measurement?.bmrKcal ?? profile.manualBmrKcal,
        );

  final activeKcal = health?.activeKcal ?? 0;
  final usesHealth = activeKcal > 0;
  final expenditure = bmr == null
      ? null
      : (usesHealth ? bmr + activeKcal : bmr * profile.activityFactor);

  final target = expenditure == null
      ? null
      : (expenditure - profile.targetDeficitKcal)
            .round()
            .clamp(1000, 6000)
            .toInt();

  final deficit = expenditure == null ? null : expenditure - totals.totals.kcal;
  final inCorridor =
      deficit != null &&
      EnergyCalculator.inDeficitCorridor(
        actualDeficitKcal: deficit,
        targetDeficitKcal: profile.targetDeficitKcal,
      );

  final proteinTarget = weight == null ? null : weight * profile.proteinGPerKg;

  return DashboardData(
    day: day,
    profile: profile,
    latestMeasurement: measurement,
    totals: totals,
    health: health,
    healthStatus: sync.status,
    bmr: bmr,
    expenditure: expenditure,
    expenditureUsesHealth: usesHealth,
    calorieTarget: target,
    deficit: deficit,
    inDeficitCorridor: inCorridor,
    proteinTargetG: proteinTarget,
  );
});

/// История замеров для экрана прогресса.
final measurementsProvider = FutureProvider<List<Measurement>>((ref) {
  return ref.watch(appDatabaseProvider).measurements.recent(limit: 120);
});
