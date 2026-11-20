import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/dashboard_data.dart';
import '../data/models/measurement.dart';
import '../data/services/dashboard_service.dart';
import '../data/services/health_service.dart';
import '../providers/app_providers.dart';
import '../providers/settings_providers.dart';

final healthServiceProvider = Provider<HealthService>((ref) => HealthService());

final dashboardServiceProvider = Provider<DashboardService>(
  (ref) => DashboardService(ref.watch(appDatabaseProvider)),
);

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
  final day = ref.watch(selectedDayProvider);
  final sync = await ref.watch(healthSyncProvider.future);
  final profile = await ref.watch(profileControllerProvider.future);
  return ref
      .watch(dashboardServiceProvider)
      .loadDay(
        day: day,
        profile: profile,
        health: sync.health,
        healthStatus: sync.status,
      );
});

/// История замеров для экрана прогресса.
final measurementsProvider = FutureProvider<List<Measurement>>((ref) {
  return ref.watch(appDatabaseProvider).measurements.recent(limit: 120);
});
