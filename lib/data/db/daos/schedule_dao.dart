import 'package:sqflite/sqflite.dart';

import '../../../core/day_key.dart';
import '../../models/enums.dart';
import '../../models/work_schedule_day.dart';
import '../tables.dart';

/// Рабочий график: одна строка на дату.
class ScheduleDao {
  ScheduleDao(this._db);

  final Database _db;

  Future<void> upsert(WorkScheduleDay day) async {
    await _db.insert(
      Tables.workSchedule,
      day.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Сохраняет распознанный график пачкой.
  Future<void> upsertAll(Iterable<WorkScheduleDay> days) async {
    final pending = days.toList(growable: false);
    if (pending.isEmpty) return;
    final batch = _db.batch();
    for (final day in pending) {
      batch.insert(
        Tables.workSchedule,
        day.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<WorkScheduleDay?> forDate(String date) async {
    final rows = await _db.query(
      Tables.workSchedule,
      where: 'date = ?',
      whereArgs: [date],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return WorkScheduleDay.fromMap(rows.first);
  }

  Future<WorkDayType?> typeForDate(String date) async {
    final day = await forDate(date);
    return day?.type;
  }

  Future<List<WorkScheduleDay>> between(String from, String to) async {
    final rows = await _db.query(
      Tables.workSchedule,
      where: 'date BETWEEN ? AND ?',
      whereArgs: [from, to],
      orderBy: 'date ASC',
    );
    return rows.map(WorkScheduleDay.fromMap).toList(growable: false);
  }

  /// Ближайшие дни от [fromDate] (по умолчанию сегодня) включительно.
  Future<List<WorkScheduleDay>> upcoming({
    int days = 14,
    String? fromDate,
  }) async {
    final today = todayKey();
    final requested = fromDate ?? today;
    final from = requested.compareTo(today) > 0 ? requested : today;
    return between(from, shiftDay(from, days - 1));
  }

  Future<List<WorkScheduleDay>> all({int limit = 400}) async {
    final rows = await _db.query(
      Tables.workSchedule,
      orderBy: 'date ASC',
      limit: limit,
    );
    return rows.map(WorkScheduleDay.fromMap).toList(growable: false);
  }

  Future<void> delete(String date) async {
    await _db.delete(Tables.workSchedule, where: 'date = ?', whereArgs: [date]);
  }

  Future<void> clear() async {
    await _db.delete(Tables.workSchedule);
  }

  Future<int> count({WorkDayType? type}) async {
    final result = type == null
        ? await _db.rawQuery('SELECT COUNT(*) FROM ${Tables.workSchedule}')
        : await _db.rawQuery(
            'SELECT COUNT(*) FROM ${Tables.workSchedule} WHERE day_type = ?',
            [type.code],
          );
    return Sqflite.firstIntValue(result) ?? 0;
  }
}
