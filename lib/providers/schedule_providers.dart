import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/day_key.dart';
import '../data/db/app_database.dart';
import '../data/models/work_schedule_day.dart';
import 'app_providers.dart';
import 'calendar_providers.dart';

/// Статус конкретного дня (смена/выходной) из загруженного графика.
final scheduleForDayProvider = FutureProvider.family<WorkScheduleDay?, String>((
  ref,
  date,
) {
  return ref.watch(appDatabaseProvider).schedule.forDate(date);
});

/// Итоговый статус дня: календарь важнее ручного графика.
final effectiveWorkDayProvider =
    FutureProvider.family<WorkScheduleDay?, String>((ref, day) async {
      final calendarType = await ref.watch(calendarWorkDayProvider(day).future);
      if (calendarType != null) {
        return WorkScheduleDay(
          date: day,
          type: calendarType,
          note: 'Из календаря',
          updatedAt: DateTime.now(),
        );
      }
      return ref.watch(scheduleForDayProvider(day).future);
    });

/// Сегодняшний статус — компактный чип в шапке дашборда.
final scheduleTodayProvider = FutureProvider<WorkScheduleDay?>((ref) {
  return ref.watch(effectiveWorkDayProvider(todayKey()).future);
});

/// Ближайшие две недели — для шита импорта и контекста тренера.
final scheduleUpcomingProvider = FutureProvider<List<WorkScheduleDay>>((ref) {
  return ref.watch(appDatabaseProvider).schedule.upcoming(days: 14);
});

final scheduleActionsProvider = Provider<ScheduleActions>(ScheduleActions.new);

class ScheduleActions {
  ScheduleActions(this._ref);

  final Ref _ref;

  AppDatabase get _database => _ref.read(appDatabaseProvider);

  Future<void> save(Iterable<WorkScheduleDay> days) async {
    await _database.schedule.upsertAll(days);
    refresh();
  }

  Future<void> remove(String date) async {
    await _database.schedule.delete(date);
    refresh();
  }

  Future<void> clear() async {
    await _database.schedule.clear();
    refresh();
  }

  Future<List<WorkScheduleDay>> loadBetween(String from, String to) {
    return _database.schedule.between(from, to);
  }

  void refresh() {
    _ref.invalidate(scheduleForDayProvider);
    _ref.invalidate(scheduleTodayProvider);
    _ref.invalidate(scheduleUpcomingProvider);
  }
}
