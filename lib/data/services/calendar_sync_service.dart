import '../db/app_database.dart';
import 'calendar_service.dart';

/// Синхронизация Android-календаря в локальный кэш.
///
/// Читаем окно «неделя назад … 45 дней вперёд»: этого хватает тренеру для
/// планирования, но кэш не разрастается. Повторный запуск чаще, чем раз в
/// 5 минут, не трогает базу.
class CalendarSyncService {
  CalendarSyncService(this._db, this._calendar);

  final AppDatabase _db;
  final CalendarService _calendar;

  static const int pastDays = 7;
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
    final from = dayStart.subtract(const Duration(days: pastDays));
    final to = dayStart.add(const Duration(days: futureDays + 1));
    final events = await _calendar.readEvents(from: from, to: to);

    await _db.calendar.replaceAll(events, syncedAt: stamp);
    await _db.settings.save(
      settings.copyWith(calendarLastSyncAt: stamp, updatedAt: stamp),
    );
    return events.length;
  }
}
