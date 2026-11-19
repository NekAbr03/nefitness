import 'package:sqflite/sqflite.dart';

import '../../models/measurement.dart';
import '../tables.dart';

/// РСЃС‚РѕСЂРёСЏ Р·Р°РјРµСЂРѕРІ С‚РµР»Р°: РІСЃС‚Р°РІРєР°, РїСЂР°РІРєР°, РІС‹Р±РѕСЂРєРё РґР»СЏ РіСЂР°С„РёРєР° Рё BMR.
class MeasurementDao {
  MeasurementDao(this._db);

  final Database _db;

  Future<Measurement> insert(Measurement measurement) async {
    final id = await _db.insert(Tables.measurements, measurement.toMap());
    return measurement.copyWith(id: id);
  }

  Future<void> update(Measurement measurement) async {
    final id = measurement.id;
    if (id == null) {
      throw ArgumentError('РќРµР»СЊР·СЏ РѕР±РЅРѕРІРёС‚СЊ Р·Р°РјРµСЂ Р±РµР· id');
    }
    await _db.update(
      Tables.measurements,
      measurement.toMap(),
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> delete(int id) async {
    await _db.delete(Tables.measurements, where: 'id = ?', whereArgs: [id]);
  }

  Future<Measurement?> byId(int id) async {
    final rows = await _db.query(
      Tables.measurements,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Measurement.fromMap(rows.first);
  }

  Future<Measurement?> latest() async {
    final rows = await _db.query(
      Tables.measurements,
      orderBy: 'measured_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Measurement.fromMap(rows.first);
  }

  Future<List<Measurement>> recent({int limit = 90}) async {
    final rows = await _db.query(
      Tables.measurements,
      orderBy: 'measured_at DESC',
      limit: limit,
    );
    return rows.map(Measurement.fromMap).toList(growable: false);
  }

  /// Р—Р°РјРµСЂС‹ Р·Р° РїРµСЂРёРѕРґ РІРєР»СЋС‡РёС‚РµР»СЊРЅРѕ, РѕС‚ СЃС‚Р°СЂС‹С… Рє РЅРѕРІС‹Рј вЂ” СѓРґРѕР±РЅРѕ РґР»СЏ РіСЂР°С„РёРєР°.
  Future<List<Measurement>> between(String fromDay, String toDay) async {
    final rows = await _db.query(
      Tables.measurements,
      where: 'day BETWEEN ? AND ?',
      whereArgs: [fromDay, toDay],
      orderBy: 'measured_at ASC',
    );
    return rows.map(Measurement.fromMap).toList(growable: false);
  }

  Future<Measurement?> latestWithBodyFat() async {
    final rows = await _db.query(
      Tables.measurements,
      where: 'body_fat_pct IS NOT NULL',
      orderBy: 'measured_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Measurement.fromMap(rows.first);
  }

  Future<int> count() async {
    final result = await _db.rawQuery(
      'SELECT COUNT(*) FROM ${Tables.measurements}',
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }
}
