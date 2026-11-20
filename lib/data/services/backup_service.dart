import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../db/app_database.dart';
import '../db/tables.dart';

/// Полный JSON-бэкап локальной базы (без API-ключа — он в secure storage).
class BackupService {
  BackupService(this._db);

  final AppDatabase _db;

  static const int formatVersion = 10;

  /// Порядок важен для внешних ключей.
  static const List<String> _tables = [
    Tables.userProfile,
    Tables.measurements,
    Tables.foodProducts,
    Tables.foodEntries,
    Tables.healthDays,
    Tables.workSchedule,
    Tables.workoutPrograms,
    Tables.exercises,
    Tables.workoutPlanItems,
    Tables.workoutCalendar,
    Tables.workoutSessions,
    Tables.exerciseLogs,
    Tables.workoutDayOverrides,
    Tables.chatMessages,
    Tables.coachNotes,
    Tables.coachMemory,
    Tables.calendarEvents,
    Tables.appSettings,
  ];

  Future<Map<String, Object?>> exportJson() async {
    final tables = <String, Object?>{};
    for (final table in _tables) {
      tables[table] = await _db.raw.query(table);
    }
    return {
      'app': 'neFitness',
      'formatVersion': formatVersion,
      'schemaVersion': AppDatabase.schemaVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'tables': tables,
    };
  }

  Future<File> exportToFile() async {
    final data = await exportJson();
    final dir = await getTemporaryDirectory();
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final file = File(p.join(dir.path, 'nefitness-backup-$stamp.json'));
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(data));
    return file;
  }

  /// Импорт полностью заменяет локальные данные.
  Future<void> importJson(Map<String, dynamic> data) async {
    final app = data['app'];
    if (app != 'neFitness') {
      throw const FormatException('Это не бэкап neFitness');
    }
    final version = data['schemaVersion'];
    if (version is! int || version > AppDatabase.schemaVersion) {
      throw const FormatException(
        'Бэкап сделан более новой версией приложения',
      );
    }
    final tables = data['tables'];
    if (tables is! Map) {
      throw const FormatException('В бэкапе нет таблиц');
    }

    await _db.raw.transaction((txn) async {
      // Удаляем в обратном порядке (дети → родители).
      for (final table in _tables.reversed) {
        await txn.delete(table);
      }
      for (final table in _tables) {
        final rows = tables[table];
        if (rows is! List) continue;
        final batch = txn.batch();
        for (final row in rows) {
          if (row is Map) {
            batch.insert(table, row.cast<String, Object?>());
          }
        }
        await batch.commit(noResult: true);
      }
    });

    // Если бэкап старый и в нём нет новых справочников — досеваем.
    await _db.ensureReferenceData();
  }
}
