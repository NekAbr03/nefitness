import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/day_key.dart';
import '../data/db/app_database.dart';
import '../data/db/database_stats.dart';
import '../data/models/daily_nutrition_totals.dart';

/// Единственный экземпляр базы. Переопределяется в `main()` после открытия,
/// поэтому остальные провайдеры всегда получают уже готовое соединение.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  throw StateError(
    'appDatabaseProvider не переопределён: AppDatabase.open() должен '
    'выполниться в main() и передать базу через ProviderScope.overrides.',
  );
});

final databaseStatsProvider = FutureProvider<DatabaseStats>((ref) {
  return ref.watch(appDatabaseProvider).stats();
});

/// Выбранный день. Позволяет листать дневник назад/вперёд и возвращаться
/// к сегодняшнему дню одной кнопкой.
final selectedDayProvider = NotifierProvider<SelectedDayController, String>(
  SelectedDayController.new,
);

class SelectedDayController extends Notifier<String> {
  @override
  String build() => todayKey();

  void setDay(String day) => state = day;

  void shift(int delta) => state = shiftDay(state, delta);

  void goToToday() => state = todayKey();
}

/// КБЖУ за выбранный день — для истории и графиков.
final dailyNutritionProvider =
    FutureProvider.family<DailyNutritionTotals, String>((ref, day) {
      return ref.watch(appDatabaseProvider).entries.totalsForDay(day);
    });
