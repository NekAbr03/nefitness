import 'package:sqflite/sqflite.dart';

import '../../models/coach_memory.dart';
import '../tables.dart';

/// Долговременная память тренера: маленькая, локальная и перезаписываемая.
///
/// Один и тот же ключ всегда обновляет существующий факт. Количество записей
/// ограничено, поэтому память не растёт бесконечно.
class CoachMemoryDao {
  CoachMemoryDao(this._db);

  final Database _db;

  Future<List<CoachMemory>> all() async {
    final rows = await _db.query(
      Tables.coachMemory,
      orderBy: 'category ASC, updated_at DESC, id DESC',
    );
    return rows.map(CoachMemory.fromMap).toList(growable: false);
  }

  Future<CoachMemory?> byKey(String key) async {
    final normalized = CoachMemory.normalizeKey(key);
    if (normalized.isEmpty) return null;
    final rows = await _db.query(
      Tables.coachMemory,
      where: 'key = ?',
      whereArgs: [normalized],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return CoachMemory.fromMap(rows.first);
  }

  /// Сохраняет факт. Если ключ уже есть — перезаписывает значение, категорию
  /// и время обновления. Возвращает актуальную запись.
  Future<CoachMemory> save({
    required String key,
    required String category,
    required String value,
    String source = 'coach',
    DateTime? now,
  }) async {
    final normalizedKey = CoachMemory.normalizeKey(key);
    if (normalizedKey.isEmpty) {
      throw ArgumentError.value(key, 'key', 'Ключ факта не может быть пустым');
    }
    var normalizedValue = value.trim();
    if (normalizedValue.isEmpty) {
      throw ArgumentError.value(value, 'value', 'Факт не может быть пустым');
    }
    if (normalizedValue.length > CoachMemory.maxValueLength) {
      normalizedValue = normalizedValue.substring(
        0,
        CoachMemory.maxValueLength,
      );
    }
    final normalizedCategory = CoachMemoryCategory.fromCode(category);
    final stamp = now ?? DateTime.now();
    final stampMs = stamp.millisecondsSinceEpoch;

    return _db.transaction((txn) async {
      final existing = await txn.query(
        Tables.coachMemory,
        where: 'key = ?',
        whereArgs: [normalizedKey],
        limit: 1,
      );

      late final int id;
      late final DateTime createdAt;
      if (existing.isEmpty) {
        id = await txn.insert(Tables.coachMemory, {
          'key': normalizedKey,
          'category': normalizedCategory.code,
          'value': normalizedValue,
          'source': source,
          'created_at': stampMs,
          'updated_at': stampMs,
        });
        createdAt = stamp;
      } else {
        id = (existing.first['id'] as num).toInt();
        createdAt = DateTime.fromMillisecondsSinceEpoch(
          (existing.first['created_at'] as num?)?.toInt() ?? stampMs,
        );
        await txn.update(
          Tables.coachMemory,
          {
            'category': normalizedCategory.code,
            'value': normalizedValue,
            'source': source,
            'updated_at': stampMs,
          },
          where: 'id = ?',
          whereArgs: [id],
        );
      }

      await _trimToLimit(txn);

      return CoachMemory(
        id: id,
        key: normalizedKey,
        category: normalizedCategory,
        value: normalizedValue,
        source: source,
        createdAt: createdAt,
        updatedAt: stamp,
      );
    });
  }

  /// Переименование/перенос факта. Если новый ключ занят, записи объединяются:
  /// старая удаляется, новая перезаписывается.
  Future<CoachMemory> updateEntry(
    CoachMemory memory, {
    String? key,
    String? category,
    String? value,
  }) async {
    final nextKey = CoachMemory.normalizeKey(key ?? memory.key);
    if (memory.id != null && nextKey != memory.key) {
      await _db.delete(
        Tables.coachMemory,
        where: 'id = ?',
        whereArgs: [memory.id],
      );
    }
    return save(
      key: nextKey,
      category: category ?? memory.category.code,
      value: value ?? memory.value,
      source: memory.source,
    );
  }

  Future<int> deleteById(int id) {
    return _db.delete(Tables.coachMemory, where: 'id = ?', whereArgs: [id]);
  }

  Future<int> deleteByKey(String key) {
    return _db.delete(
      Tables.coachMemory,
      where: 'key = ?',
      whereArgs: [CoachMemory.normalizeKey(key)],
    );
  }

  Future<void> clear() async {
    await _db.delete(Tables.coachMemory);
  }

  Future<int> count() async {
    final result = await _db.rawQuery(
      'SELECT COUNT(*) FROM ${Tables.coachMemory}',
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Приблизительный объём текста памяти — для экрана управления.
  Future<int> totalChars() async {
    final result = await _db.rawQuery(
      'SELECT COALESCE(SUM(LENGTH(value)), 0) FROM ${Tables.coachMemory}',
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Компактный дайджест для системного промпта. Полные значения обрезаются,
  /// чтобы даже 80 фактов не съедали весь контекст модели.
  Future<String> digest({int maxChars = CoachMemory.digestMaxChars}) async {
    final items = await all();
    if (items.isEmpty) return 'Память пуста.';

    final buffer = StringBuffer();
    var used = 0;
    var included = 0;

    for (final category in CoachMemoryCategory.values) {
      final group = items
          .where((item) => item.category == category)
          .toList(growable: false);
      if (group.isEmpty) continue;

      final header = '${category.label}:';
      if (used + header.length + 1 > maxChars) break;
      buffer.writeln(header);
      used += header.length + 1;

      for (final item in group) {
        final value = item.value.length > 280
            ? '${item.value.substring(0, 280)}…'
            : item.value;
        final line = '• ${item.key}: ${value.replaceAll('\n', ' ')}';
        if (used + line.length + 1 > maxChars) {
          buffer.writeln('• …');
          return buffer.toString().trimRight();
        }
        buffer.writeln(line);
        used += line.length + 1;
        included++;
      }
    }

    final omitted = items.length - included;
    if (omitted > 0) {
      buffer.writeln('• … и ещё $omitted факт(ов)');
    }
    return buffer.toString().trimRight();
  }

  Future<void> _trimToLimit(Transaction txn) async {
    final count =
        Sqflite.firstIntValue(
          await txn.rawQuery('SELECT COUNT(*) FROM ${Tables.coachMemory}'),
        ) ??
        0;
    final excess = count - CoachMemory.maxEntries;
    if (excess <= 0) return;
    await txn.rawDelete(
      '''
      DELETE FROM ${Tables.coachMemory}
      WHERE id IN (
        SELECT id FROM ${Tables.coachMemory}
        ORDER BY updated_at ASC, id ASC
        LIMIT ?
      )
      ''',
      [excess],
    );
  }
}
