import '../../core/energy.dart';
import '../db/app_database.dart';
import '../models/dashboard_data.dart';
import '../models/health_day.dart';
import '../models/user_profile.dart';

/// Считает дневной дашборд из локальной базы.
///
/// Вынесено из Riverpod-провайдера, чтобы те же цифры мог использовать
/// виджет: он обновляется без запущенного UI и без выбранного дня.
class DashboardService {
  DashboardService(this._db);

  final AppDatabase _db;

  Future<DashboardData> loadDay({
    required String day,
    UserProfile? profile,
    HealthDay? health,
    HealthSyncStatus healthStatus = HealthSyncStatus.synced,
    DateTime? now,
  }) async {
    final actualProfile =
        profile ?? await _db.profile.ensure(UserProfile.initial);
    final measurement = await _db.measurements.latest();
    final totals = await _db.entries.totalsForDay(day);
    final actualHealth = health ?? await _db.health.forDay(day);
    final actualNow = now ?? DateTime.now();

    final weightKg = measurement?.weightKg;
    final weight = weightKg == null || weightKg <= 0 ? null : weightKg;

    final bmr = weight == null
        ? null
        : EnergyCalculator.resolveBmr(
            sex: actualProfile.sex,
            weightKg: weight,
            heightCm: actualProfile.heightCm,
            age: actualProfile.ageAt(actualNow),
            bodyFatPct: measurement?.bodyFatPct,
            manualBmrKcal: measurement?.bmrKcal ?? actualProfile.manualBmrKcal,
          );

    final activeKcal = actualHealth?.activeKcal ?? 0;
    final usesHealth = activeKcal > 0;
    final expenditure = bmr == null
        ? null
        : (usesHealth ? bmr + activeKcal : bmr * actualProfile.activityFactor);

    final target = expenditure == null
        ? null
        : (expenditure - actualProfile.targetDeficitKcal)
              .round()
              .clamp(1000, 6000)
              .toInt();

    final deficit = expenditure == null
        ? null
        : expenditure - totals.totals.kcal;
    final inCorridor =
        deficit != null &&
        EnergyCalculator.inDeficitCorridor(
          actualDeficitKcal: deficit,
          targetDeficitKcal: actualProfile.targetDeficitKcal,
        );

    final proteinTarget = weight == null
        ? null
        : weight * actualProfile.proteinGPerKg;

    return DashboardData(
      day: day,
      profile: actualProfile,
      latestMeasurement: measurement,
      totals: totals,
      health: actualHealth,
      healthStatus: healthStatus,
      bmr: bmr,
      expenditure: expenditure,
      expenditureUsesHealth: usesHealth,
      calorieTarget: target,
      deficit: deficit,
      inDeficitCorridor: inCorridor,
      proteinTargetG: proteinTarget,
    );
  }
}
