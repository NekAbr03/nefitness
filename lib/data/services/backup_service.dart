import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../db/app_database.dart';
import '../db/drink_kinds.dart';
import '../db/tables.dart';

/// Полный JSON-бэкап локальной базы (без API-ключа — он в secure storage).
class BackupService {
  BackupService(this._db);

  final AppDatabase _db;

  static const int formatVersion = 12;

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

    // Фото чата лежат файлами; в JSON кладём их base64, иначе после
    // восстановления на другом телефоне сообщения останутся без картинок.
    // Ограничиваем вклад фото, чтобы бэкап не превращался в сотни мегабайт.
    final chatImages = <String, String>{};
    var imageBytesTotal = 0;
    const maxImageBytes = 30 * 1024 * 1024;
    final chatRows = tables[Tables.chatMessages];
    if (chatRows is List) {
      for (final row in chatRows.reversed) {
        if (row is! Map) continue;
        final path = row['image_path'];
        if (path is! String || path.isEmpty) continue;
        final file = File(path);
        if (!await file.exists()) continue;
        try {
          final bytes = await file.readAsBytes();
          if (imageBytesTotal + bytes.length > maxImageBytes) continue;
          imageBytesTotal += bytes.length;
          chatImages[p.basename(path)] = base64Encode(bytes);
        } catch (_) {
          // Битый файл не должен ломать весь бэкап.
        }
      }
    }

    return {
      'app': 'neFitness',
      'formatVersion': formatVersion,
      'schemaVersion': AppDatabase.schemaVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'tables': tables,
      'chatImages': chatImages,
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

    final restoredImages = await _restoreChatImages(data['chatImages']);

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
          if (row is! Map) continue;
          final values = Map<String, Object?>.of(row.cast<String, Object?>());
          if (table == Tables.chatMessages) {
            final path = values['image_path'];
            values['image_path'] = path is String
                ? restoredImages[p.basename(path)]
                : null;
          }
          batch.insert(table, values);
        }
        await batch.commit(noResult: true);
      }
    });

    // Если бэкап старый и в нём нет новых справочников — досеваем.
    await _db.ensureReferenceData();
    await normalizeDrinkKinds(_db.raw);
  }

  Future<Map<String, String>> _restoreChatImages(Object? raw) async {
    if (raw is! Map || raw.isEmpty) return const {};
    final dir = Directory(
      p.join((await getApplicationSupportDirectory()).path, 'chat_images'),
    );
    await dir.create(recursive: true);

    final restored = <String, String>{};
    for (final entry in raw.entries) {
      final encoded = entry.value;
      if (encoded is! String || encoded.isEmpty) continue;
      final name = p.basename(entry.key.toString());
      if (name.isEmpty) continue;
      try {
        final bytes = base64Decode(encoded);
        final file = File(p.join(dir.path, name));
        await file.writeAsBytes(bytes, flush: true);
        restored[name] = file.path;
      } catch (_) {
        // Повреждённая картинка не отменяет восстановление остальных данных.
      }
    }
    return restored;
  }
}
