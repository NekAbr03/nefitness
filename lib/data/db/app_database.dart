import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'daos/chat_dao.dart';
import 'daos/coach_memory_dao.dart';
import 'daos/calendar_dao.dart';
import 'daos/food_entry_dao.dart';
import 'daos/health_dao.dart';
import 'daos/measurement_dao.dart';
import 'daos/product_dao.dart';
import 'daos/profile_dao.dart';
import 'daos/schedule_dao.dart';
import 'daos/settings_dao.dart';
import 'daos/workout_dao.dart';
import 'daos/workout_plan_dao.dart';
import 'database_stats.dart';
import 'schema.dart';
import 'tables.dart';

/// Единственная точка входа в локальную SQLite-базу.
///
/// Открывается один раз в `main()` и раздаётся через Riverpod. Все DAO — тонкие
/// обёртки над одним и тем же [Database], поэтому транзакции между ними
/// доступны через [transaction].
class AppDatabase {
  AppDatabase._(this._db);

  final Database _db;

  static const int schemaVersion = 16;
  static const String fileName = 'recomp.db';

  /// Миграции по номеру целевой версии. Шаг применяется ровно один раз при
  /// переходе `oldVersion → oldVersion + 1`. Для новой версии достаточно
  /// добавить запись `2: upgradeToV2` — остальной код не меняется.
  static final Map<int, Future<void> Function(DatabaseExecutor)> _migrations =
      <int, Future<void> Function(DatabaseExecutor)>{
        1: createSchemaV1,
        2: upgradeToV2,
        3: upgradeToV3,
        4: upgradeToV4,
        5: upgradeToV5,
        6: upgradeToV6,
        7: upgradeToV7,
        8: upgradeToV8,
        9: upgradeToV9,
        10: upgradeToV10,
        11: upgradeToV11,
        12: upgradeToV12,
        13: upgradeToV13,
        14: upgradeToV14,
        15: upgradeToV15,
        16: upgradeToV16,
      };

  late final ProfileDao profile = ProfileDao(_db);
  late final MeasurementDao measurements = MeasurementDao(_db);
  late final ProductDao products = ProductDao(_db);
  late final FoodEntryDao entries = FoodEntryDao(_db);
  late final HealthDao health = HealthDao(_db);
  late final WorkoutDao workouts = WorkoutDao(_db);
  late final WorkoutPlanDao workoutPlans = WorkoutPlanDao(_db);
  late final SettingsDao settings = SettingsDao(_db);
  late final ScheduleDao schedule = ScheduleDao(_db);
  late final ChatDao chat = ChatDao(_db);
  late final CoachMemoryDao memories = CoachMemoryDao(_db);
  late final CalendarDao calendar = CalendarDao(_db);

  String get path => _db.path;

  Database get raw => _db;

  /// Открывает базу. [path] и [factory] нужны только для тестов и импорта.
  static Future<AppDatabase> open({
    String? path,
    DatabaseFactory? factory,
  }) async {
    final dbFactory = factory ?? databaseFactory;
    final databasePath =
        path ?? p.join(await dbFactory.getDatabasesPath(), fileName);

    final db = await dbFactory.openDatabase(
      databasePath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: _onConfigure,
        onCreate: (db, version) => _migrate(db, 1, version),
        onUpgrade: (db, oldVersion, newVersion) =>
            _migrate(db, oldVersion + 1, newVersion),
        onDowngrade: (db, oldVersion, newVersion) async {
          throw StateError(
            'Откат схемы с $oldVersion до $newVersion не поддерживается. '
            'Восстановите базу из JSON-бэкапа.',
          );
        },
      ),
    );

    final appDatabase = AppDatabase._(db);
    await appDatabase.ensureReferenceData();
    return appDatabase;
  }

  /// Самовосстановление справочника: если миграция когда-то не досидила
  /// упражнения (или база пришла из старого бэкапа), засеваем их при открытии.
  Future<void> ensureReferenceData() async {
    final count =
        Sqflite.firstIntValue(
          await _db.rawQuery('SELECT COUNT(*) FROM ${Tables.exercises}'),
        ) ??
        0;
    final planCount =
        Sqflite.firstIntValue(
          await _db.rawQuery('SELECT COUNT(*) FROM ${Tables.workoutPlanItems}'),
        ) ??
        0;
    final calendarCount =
        Sqflite.firstIntValue(
          await _db.rawQuery('SELECT COUNT(*) FROM ${Tables.workoutCalendar}'),
        ) ??
        0;
    final sessionCount =
        Sqflite.firstIntValue(
          await _db.rawQuery('SELECT COUNT(*) FROM ${Tables.workoutSessions}'),
        ) ??
        0;
    debugPrint(
      'neFitness DB: exercises=$count plans=$planCount calendar=$calendarCount '
      'sessions=$sessionCount',
    );
    if (count == 0 || (planCount == 0 && sessionCount == 0)) {
      await seedWorkoutDefaults(_db);
    }
    if (calendarCount == 0) {
      await seedWorkoutCalendar(_db);
    }

    final programCount =
        Sqflite.firstIntValue(
          await _db.rawQuery('SELECT COUNT(*) FROM ${Tables.workoutPrograms}'),
        ) ??
        0;
    if (programCount == 0) {
      await seedWorkoutPrograms(_db);
    }
  }

  static Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  static Future<void> _migrate(
    DatabaseExecutor db,
    int fromVersion,
    int toVersion,
  ) async {
    for (var version = fromVersion; version <= toVersion; version++) {
      final step = _migrations[version];
      if (step == null) {
        throw StateError('Нет миграции для версии схемы $version');
      }
      await step(db);
    }
  }

  /// Общая транзакция для операций, затрагивающих несколько таблиц
  /// (например, импорт бэкапа).
  Future<T> transaction<T>(
    Future<T> Function(Transaction txn) action, {
    bool exclusive = false,
  }) => _db.transaction(action, exclusive: exclusive);

  Future<DatabaseStats> stats() async {
    final productCount = await _count(Tables.foodProducts);
    final entryCount = await _count(Tables.foodEntries);
    final measurementCount = await _count(Tables.measurements);
    final healthDayCount = await _count(Tables.healthDays);
    final workoutCount = await _count(Tables.workoutSessions);
    final memoryCount = await _count(Tables.coachMemory);
    final calendarEventCount = await _count(Tables.calendarEvents);

    var sizeBytes = 0;
    final file = File(_db.path);
    if (await file.exists()) {
      sizeBytes = await file.length();
    }

    return DatabaseStats(
      path: _db.path,
      schemaVersion: schemaVersion,
      sizeBytes: sizeBytes,
      productCount: productCount,
      entryCount: entryCount,
      measurementCount: measurementCount,
      healthDayCount: healthDayCount,
      workoutCount: workoutCount,
      memoryCount: memoryCount,
      calendarEventCount: calendarEventCount,
    );
  }

  Future<int> _count(String table) async {
    final result = await _db.rawQuery('SELECT COUNT(*) FROM $table');
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<void> close() => _db.close();
}
