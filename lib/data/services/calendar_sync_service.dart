import '../db/app_database.dart';
import 'calendar_service.dart';

/// Синхронизация Android-календаря в локальный кэш.
///
/// Читаем окно «начало текущего месяца … 45 дней вперёд»: этого хватает,
/// чтобы листать любую неделю текущего месяца и планировать вперёд.
/// Повторный запуск чаще, чем раз в 5 минут, не трогает базу.
class CalendarSyncService {
  CalendarSyncService(this._db, this._calendar);

  final AppDatabase _db;
  final CalendarService _calendar;

  static const int futureDays = 45;
  static const Duration minInterval = Duration(minutes: 5);

  Future<int> sync({bool force = false, DateTime? now}) async {
    final settings = await _db.settings.getOrCreate();
    if (!settings.calendarEnabled) {
      if (await _db.calendar.count() > 0) {
        await _db.calendar.clear();
      }
      return 0;
    }

    final stamp = now ?? DateTime.now();
    final last = settings.calendarLastSyncAt;
    if (!force &&
        last != null &&
        stamp.difference(last) < minInterval &&
        await _db.calendar.count() > 0) {
      return _db.calendar.count();
    }

    if (!await _calendar.hasPermissions()) {
      if (await _db.calendar.count() > 0) {
        await _db.calendar.clear();
      }
      return 0;
    }

    final dayStart = DateTime(stamp.year, stamp.month, stamp.day);
    // Первая неделя месяца может начинаться в предыдущем месяце.
    final from = DateTime(
      stamp.year,
      stamp.month,
      1,
    ).subtract(const Duration(days: 7));
    final to = dayStart.add(const Duration(days: futureDays + 1));
    final events = await _calendar.readEvents(from: from, to: to);

    await _db.calendar.replaceAll(events, syncedAt: stamp);
    await _db.settings.save(
      settings.copyWith(calendarLastSyncAt: stamp, updatedAt: stamp),
    );
    return events.length;
  }
}
