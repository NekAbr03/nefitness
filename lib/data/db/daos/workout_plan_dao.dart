import 'package:sqflite/sqflite.dart';

import '../../models/enums.dart';
import '../../models/exercise.dart';
import '../../models/workout_plan_item.dart';
import '../../models/parsed_workout_plan.dart';
import '../../models/workout_day_override.dart';
import '../../models/workout_week_day.dart';
import '../schema.dart';
import '../tables.dart';

/// Программа тренировок: библиотека упражнений и пункты плана по дням.
class WorkoutPlanDao {
  WorkoutPlanDao(this._db);

  final Database _db;

  Future<List<Exercise>> catalog() async {
    final rows = await _db.query(
      Tables.exercises,
      orderBy: 'name COLLATE NOCASE',
    );
    return rows.map(Exercise.fromMap).toList(growable: false);
  }

  Future<Exercise?> exercise(String key) async {
    final rows = await _db.query(
      Tables.exercises,
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Exercise.fromMap(rows.first);
  }

  Future<void> saveExercise(Exercise exercise) async {
    await _db.insert(
      Tables.exercises,
      exercise.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteExercise(String key) async {
    await _db.delete(Tables.exercises, where: 'key = ?', whereArgs: [key]);
  }

  Future<List<WorkoutPlanEntry>> entriesForDay(int programDay) async {
    final itemRows = await _db.query(
      Tables.workoutPlanItems,
      where: 'program_day = ?',
      whereArgs: [programDay],
      orderBy: 'position ASC',
    );
    if (itemRows.isEmpty) return const [];

    final keys = itemRows
        .map((row) => row['exercise_key'] as String?)
        .whereType<String>()
        .toSet()
        .toList(growable: false);
    if (keys.isEmpty) return const [];

    final placeholders = List.filled(keys.length, '?').join(', ');
    final exerciseRows = await _db.query(
      Tables.exercises,
      where: 'key IN ($placeholders)',
      whereArgs: keys,
    );
    final byKey = {
      for (final row in exerciseRows)
        (row['key'] as String): Exercise.fromMap(row),
    };

    final entries = <WorkoutPlanEntry>[];
    for (final row in itemRows) {
      final item = WorkoutPlanItem.fromMap(row);
      final exercise = byKey[item.exerciseKey];
      if (exercise == null) continue;
      entries.add(WorkoutPlanEntry(item: item, exercise: exercise));
    }
    return entries;
  }

  /// Полностью заменяет программу дня (порядок, подходы, отдых).
  Future<void> replaceDay(int programDay, List<WorkoutPlanItem> items) async {
    await _db.transaction((txn) async {
      await txn.delete(
        Tables.workoutPlanItems,
        where: 'program_day = ?',
        whereArgs: [programDay],
      );
      for (var index = 0; index < items.length; index++) {
        final item = items[index].copyWith(
          programDay: programDay,
          position: index,
        );
        await txn.insert(Tables.workoutPlanItems, item.toMap());
      }
    });
  }

  Future<void> clearDay(int programDay) async {
    await _db.delete(
      Tables.workoutPlanItems,
      where: 'program_day = ?',
      whereArgs: [programDay],
    );
  }

  /// Убирает упражнения из плана, на которые больше никто не ссылается.
  Future<void> pruneOrphanExercises() async {
    await _db.rawDelete('''
      DELETE FROM ${Tables.exercises}
      WHERE is_custom = 1
        AND key NOT IN (SELECT exercise_key FROM ${Tables.workoutPlanItems})
        AND key NOT IN (SELECT exercise_key FROM ${Tables.exerciseLogs})
    ''');
  }

  static Exercise? fromKind({
    required String key,
    required String name,
    required String description,
    required ExerciseKind kind,
    required int sets,
    int? targetReps,
    int? targetSeconds,
    int restSeconds = 90,
  }) {
    final now = DateTime.now();
    return Exercise(
      key: key,
      name: name,
      description: description,
      kind: kind,
      sets: sets,
      targetReps: targetReps,
      targetSeconds: targetSeconds,
      restSeconds: restSeconds,
      isCustom: true,
      updatedAt: now,
    );
  }

  Future<List<WorkoutWeekDay>> week() async {
    final rows = await _db.query(
      Tables.workoutCalendar,
      orderBy: 'weekday ASC',
    );
    return rows.map(WorkoutWeekDay.fromMap).toList(growable: false);
  }

  Future<WorkoutWeekDay?> forWeekday(int weekday) async {
    final rows = await _db.query(
      Tables.workoutCalendar,
      where: 'weekday = ?',
      whereArgs: [weekday],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return WorkoutWeekDay.fromMap(rows.first);
  }

  Future<void> saveWeekday(int weekday, int? programDay) async {
    await _db.insert(Tables.workoutCalendar, {
      'weekday': weekday,
      'program_day': programDay,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> saveWeek(Iterable<WorkoutWeekDay> days) async {
    final batch = _db.batch();
    for (final day in days) {
      batch.insert(
        Tables.workoutCalendar,
        day.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  /// Возвращает базовые упражнения и программу обоих дней.
  Future<void> restoreDefaults() => seedWorkoutDefaults(_db);

  Future<Map<int, String>> programNames() async {
    final rows = await _db.query(Tables.workoutPrograms, orderBy: 'id ASC');
    return {
      for (final row in rows)
        (row['id'] as num).toInt(): row['name'] as String? ?? 'Программа',
    };
  }

  Future<void> renameProgram(int id, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    await _db.insert(Tables.workoutPrograms, {
      'id': id,
      'name': trimmed,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> saveOverride(
    String date,
    int programId,
    List<ParsedExercise> items,
  ) async {
    final override = WorkoutDayOverride(
      date: date,
      programId: programId,
      items: items,
      updatedAt: DateTime.now(),
    );
    await _db.insert(
      Tables.workoutDayOverrides,
      override.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Корректировки за диапазон дат: ключ — `yyyy-MM-dd`.
  Future<Map<String, WorkoutDayOverride>> overridesBetween(
    String from,
    String to,
  ) async {
    final rows = await _db.query(
      Tables.workoutDayOverrides,
      where: 'date BETWEEN ? AND ?',
      whereArgs: [from, to],
    );
    return {
      for (final row in rows)
        (row['date'] as String? ?? ''): WorkoutDayOverride.fromMap(row),
    };
  }

  Future<WorkoutDayOverride?> overrideFor(String date) async {
    final rows = await _db.query(
      Tables.workoutDayOverrides,
      where: 'date = ?',
      whereArgs: [date],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return WorkoutDayOverride.fromMap(rows.first);
  }

  Future<void> clearOverride(String date) async {
    await _db.delete(
      Tables.workoutDayOverrides,
      where: 'date = ?',
      whereArgs: [date],
    );
  }

  Future<void> saveCoachNote(String date, String text) async {
    await _db.insert(Tables.coachNotes, {
      'date': date,
      'text': text,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<String?> coachNoteFor(String date) async {
    final rows = await _db.query(
      Tables.coachNotes,
      where: 'date = ?',
      whereArgs: [date],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['text'] as String?;
  }

  Future<void> clearCoachNote(String date) async {
    await _db.delete(Tables.coachNotes, where: 'date = ?', whereArgs: [date]);
  }
}
