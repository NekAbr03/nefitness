import 'package:sqflite/sqflite.dart';

import '../../models/app_settings.dart';
import '../tables.dart';

/// РќРµСЃРµРєСЂРµС‚РЅС‹Рµ РЅР°СЃС‚СЂРѕР№РєРё: РѕРґРЅР° СЃС‚СЂРѕРєР° `id = 1`.
class SettingsDao {
  SettingsDao(this._db);

  final Database _db;

  Future<AppSettings?> get() async {
    final rows = await _db.query(
      Tables.appSettings,
      where: 'id = ?',
      whereArgs: [AppSettings.singletonId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return AppSettings.fromMap(rows.first);
  }

  /// Р§РёС‚Р°РµС‚ РЅР°СЃС‚СЂРѕР№РєРё, РїРѕРґСЃС‚Р°РІР»СЏСЏ РґРµС„РѕР»С‚РЅС‹Рµ Р·РЅР°С‡РµРЅРёСЏ РїСЂРё РїРµСЂРІРѕРј Р·Р°РїСѓСЃРєРµ.
  Future<AppSettings> getOrCreate({DateTime? now}) async {
    final existing = await get();
    if (existing != null) return existing;
    final defaults = AppSettings.defaults(now: now);
    await save(defaults);
    return defaults;
  }

  Future<void> save(AppSettings settings) async {
    await _db.insert(
      Tables.appSettings,
      settings.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> touchHealthSync(DateTime syncedAt) async {
    final current = await getOrCreate(now: syncedAt);
    await save(
      current.copyWith(lastHealthSyncAt: syncedAt, updatedAt: syncedAt),
    );
  }
}
