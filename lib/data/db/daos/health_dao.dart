import 'package:sqflite/sqflite.dart';

import '../../models/health_day.dart';
import '../tables.dart';

/// РЎСѓС‚РєРё Health Connect: РѕРґРЅР° СЃС‚СЂРѕРєР° РЅР° РґРµРЅСЊ, РїРµСЂРµР·Р°РїРёСЃСЊ РїСЂРё СЃРёРЅС…СЂРѕРЅРёР·Р°С†РёРё.
class HealthDao {
  HealthDao(this._db);

  final Database _db;

  Future<void> upsert(HealthDay day) async {
    await _db.insert(
      Tables.healthDays,
      day.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> upsertAll(Iterable<HealthDay> days) async {
    final list = days.toList(growable: false);
    if (list.isEmpty) return;
    final batch = _db.batch();
    for (final day in list) {
      batch.insert(
        Tables.healthDays,
        day.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<HealthDay?> forDay(String day) async {
    final rows = await _db.query(
      Tables.healthDays,
      where: 'day = ?',
      whereArgs: [day],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return HealthDay.fromMap(rows.first);
  }

  /// РџРѕСЃР»РµРґРЅРёРµ [limit] РґРЅРµР№ РѕС‚ РЅРѕРІС‹С… Рє СЃС‚Р°СЂС‹Рј.
  Future<List<HealthDay>> recent({int limit = 14}) async {
    final rows = await _db.query(
      Tables.healthDays,
      orderBy: 'day DESC',
      limit: limit,
    );
    return rows.map(HealthDay.fromMap).toList(growable: false);
  }

  /// Р”РЅРё РІ РґРёР°РїР°Р·РѕРЅРµ РІРєР»СЋС‡РёС‚РµР»СЊРЅРѕ, РѕС‚ СЃС‚Р°СЂС‹С… Рє РЅРѕРІС‹Рј.
  Future<List<HealthDay>> between(String fromDay, String toDay) async {
    final rows = await _db.query(
      Tables.healthDays,
      where: 'day BETWEEN ? AND ?',
      whereArgs: [fromDay, toDay],
      orderBy: 'day ASC',
    );
    return rows.map(HealthDay.fromMap).toList(growable: false);
  }

  /// РџРѕСЃР»РµРґРЅСЏСЏ РЅРѕС‡СЊ, РїРѕ РєРѕС‚РѕСЂРѕР№ РµСЃС‚СЊ РґР°РЅРЅС‹Рµ СЃРЅР°.
  Future<HealthDay?> latestWithSleep() async {
    final rows = await _db.query(
      Tables.healthDays,
      where: 'sleep_minutes IS NOT NULL',
      orderBy: 'day DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return HealthDay.fromMap(rows.first);
  }

  Future<DateTime?> lastSyncAt() async {
    final rows = await _db.query(
      Tables.healthDays,
      columns: ['synced_at'],
      orderBy: 'synced_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final value = rows.first['synced_at'];
    return value == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch((value as num).toInt());
  }

  Future<void> deleteBefore(String day) async {
    await _db.delete(Tables.healthDays, where: 'day < ?', whereArgs: [day]);
  }
}
