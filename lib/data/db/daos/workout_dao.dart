import 'package:sqflite/sqflite.dart';

import '../../../core/day_key.dart';
import '../../models/exercise_log.dart';
import '../../models/workout_session.dart';
import '../tables.dart';

/// Тренировки: сессия на пару (день, номер программы) и подходы к ней.
class WorkoutDao {
  WorkoutDao(this._db);

  final Database _db;

  Future<WorkoutSession?> sessionForDay(String day, int programDay) async {
    final rows = await _db.query(
      Tables.workoutSessions,
      where: 'day = ? AND program_day = ?',
      whereArgs: [day, programDay],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return WorkoutSession.fromMap(rows.first);
  }

  /// Открывает сессию дня или возвращает уже начатую.
  Future<WorkoutSession> startSession({
    required int programDay,
    String? day,
    DateTime? startedAt,
  }) async {
    final key = day ?? todayKey();
    final existing = await sessionForDay(key, programDay);
    if (existing != null) return existing;

    final now = startedAt ?? DateTime.now();
    final session = WorkoutSession(
      day: key,
      programDay: programDay,
      startedAt: now,
    );
    final id = await _db.insert(Tables.workoutSessions, session.toMap());
    return session.copyWith(id: id);
  }

  Future<void> finishSession(int sessionId, {DateTime? finishedAt}) async {
    await _db.update(
      Tables.workoutSessions,
      {'finished_at': (finishedAt ?? DateTime.now()).millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [sessionId],
    );
  }

  Future<void> saveNote(int sessionId, String? note) async {
    await _db.update(
      Tables.workoutSessions,
      {'note': note},
      where: 'id = ?',
      whereArgs: [sessionId],
    );
  }

  Future<List<ExerciseLog>> logsForSession(int sessionId) async {
    final rows = await _db.query(
      Tables.exerciseLogs,
      where: 'session_id = ?',
      whereArgs: [sessionId],
      orderBy: 'exercise_key ASC, set_index ASC',
    );
    return rows.map(ExerciseLog.fromMap).toList(growable: false);
  }

  /// Полностью заменяет набор подходов сессии — так чек-лист сохраняется
  /// одним вызовом, без отслеживания id каждой строки.
  Future<void> replaceLogs(int sessionId, Iterable<ExerciseLog> logs) async {
    final pending = logs.toList(growable: false);
    await _db.transaction((txn) async {
      await txn.delete(
        Tables.exerciseLogs,
        where: 'session_id = ?',
        whereArgs: [sessionId],
      );
      for (final log in pending) {
        await txn.insert(
          Tables.exerciseLogs,
          log.copyWith(sessionId: sessionId).toMap(),
        );
      }
    });
  }

  Future<void> toggleLog(int logId, {required bool completed}) async {
    await _db.update(
      Tables.exerciseLogs,
      {'completed': completed ? 1 : 0},
      where: 'id = ?',
      whereArgs: [logId],
    );
  }

  Future<List<WorkoutSession>> recentSessions({int limit = 20}) async {
    final rows = await _db.query(
      Tables.workoutSessions,
      orderBy: 'day DESC, program_day ASC',
      limit: limit,
    );
    return rows.map(WorkoutSession.fromMap).toList(growable: false);
  }

  /// Предыдущая завершённая сессия той же программы — чтобы показать
  /// прогресс по повторам и удержаниям.
  Future<WorkoutSession?> previousFinished(
    int programDay,
    String beforeDay,
  ) async {
    final rows = await _db.query(
      Tables.workoutSessions,
      where: 'program_day = ? AND day < ? AND finished_at IS NOT NULL',
      whereArgs: [programDay, beforeDay],
      orderBy: 'day DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return WorkoutSession.fromMap(rows.first);
  }

  Future<int> completedCount({int programDay = 0}) async {
    final where = programDay == 0
        ? 'finished_at IS NOT NULL'
        : 'finished_at IS NOT NULL AND program_day = ?';
    final result = await _db.rawQuery(
      'SELECT COUNT(*) FROM ${Tables.workoutSessions} WHERE $where',
      programDay == 0 ? null : [programDay],
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<bool> isCompleted(String day, int programDay) async {
    final session = await sessionForDay(day, programDay);
    return session?.isFinished ?? false;
  }

  /// Завершённые сессии за диапазон: ключи `day|program_day`.
  Future<Set<String>> completedSessionKeys(String from, String to) async {
    final rows = await _db.query(
      Tables.workoutSessions,
      columns: ['day', 'program_day'],
      where: 'day BETWEEN ? AND ? AND finished_at IS NOT NULL',
      whereArgs: [from, to],
    );
    return {for (final row in rows) '${row['day']}|${row['program_day']}'};
  }

  /// Ручная отметка «выполнено» без прохождения сессии.
  Future<void> setCompleted(
    String day,
    int programDay, {
    required bool completed,
  }) async {
    final session = await sessionForDay(day, programDay);
    if (!completed) {
      final id = session?.id;
      if (id == null) return;
      await _db.update(
        Tables.workoutSessions,
        {'finished_at': null},
        where: 'id = ?',
        whereArgs: [id],
      );
      return;
    }

    final started =
        session ?? await startSession(programDay: programDay, day: day);
    final id = started.id;
    if (id == null) return;
    await finishSession(id);
  }
}
