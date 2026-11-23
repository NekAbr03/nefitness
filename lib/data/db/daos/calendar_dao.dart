import 'package:sqflite/sqflite.dart';

import '../../models/calendar_event.dart';
import '../tables.dart';

/// Локальный кэш событий Android-календаря.
///
/// Кэш полностью перезаписывается синхронизацией: так не нужно сопоставлять
/// повторяющиеся события и удалённые экземпляры.
class CalendarDao {
  CalendarDao(this._db);

  final Database _db;

  Future<void> replaceAll(
    List<CalendarEvent> events, {
    required DateTime syncedAt,
  }) async {
    await _db.transaction((txn) async {
      await txn.delete(Tables.calendarEvents);
      final batch = txn.batch();
      for (final event in events) {
        batch.insert(Tables.calendarEvents, {
          'event_id': event.eventId,
          'calendar_id': event.calendarId,
          'calendar_name': event.calendarName,
          'title': event.title,
          'start_at': event.startAt.millisecondsSinceEpoch,
          'end_at': event.endAt.millisecondsSinceEpoch,
          'all_day': event.allDay ? 1 : 0,
          'location': event.location,
          'description': event.description,
          'availability': event.availability,
          'synced_at': syncedAt.millisecondsSinceEpoch,
        });
      }
      await batch.commit(noResult: true);
    });
  }

  Future<List<CalendarEvent>> between(DateTime from, DateTime to) async {
    final rows = await _db.query(
      Tables.calendarEvents,
      where: 'end_at >= ? AND start_at <= ?',
      whereArgs: [from.millisecondsSinceEpoch, to.millisecondsSinceEpoch],
      orderBy: 'start_at ASC, end_at ASC',
    );
    return rows.map(CalendarEvent.fromMap).toList(growable: false);
  }

  Future<List<CalendarEvent>> forDay(String day) async {
    final start = DateTime.parse(day);
    final end = start.add(const Duration(days: 1));
    // Полуоткрытый интервал: all-day событие с end в полночь следующего дня
    // не должно попадать в оба дня. Иначе «Выходной»/смена размножаются.
    final rows = await _db.query(
      Tables.calendarEvents,
      where: 'end_at > ? AND start_at < ?',
      whereArgs: [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch],
      orderBy: 'start_at ASC, end_at ASC',
    );
    return rows.map(CalendarEvent.fromMap).toList(growable: false);
  }

  Future<int> count() async {
    final result = await _db.rawQuery(
      'SELECT COUNT(*) FROM ${Tables.calendarEvents}',
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<void> clear() async {
    await _db.delete(Tables.calendarEvents);
  }
}
