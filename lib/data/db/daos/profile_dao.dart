import 'package:sqflite/sqflite.dart';

import '../../models/user_profile.dart';
import '../tables.dart';

/// РџСЂРѕС„РёР»СЊ РїРѕР»СЊР·РѕРІР°С‚РµР»СЏ: РѕРґРЅР° СЃС‚СЂРѕРєР°, РїРѕСЌС‚РѕРјСѓ API РјРёРЅРёРјР°Р»СЊРЅС‹Р№.
class ProfileDao {
  ProfileDao(this._db);

  final Database _db;

  Future<UserProfile?> get() async {
    final rows = await _db.query(
      Tables.userProfile,
      where: 'id = ?',
      whereArgs: [UserProfile.singletonId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return UserProfile.fromMap(rows.first);
  }

  Future<void> save(UserProfile profile) async {
    await _db.insert(
      Tables.userProfile,
      profile.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Р’РѕР·РІСЂР°С‰Р°РµС‚ РїСЂРѕС„РёР»СЊ, СЃРѕР·РґР°РІР°СЏ РµРіРѕ С‡РµСЂРµР· [factory], РµСЃР»Рё Р±Р°Р·Р° РїСѓСЃС‚Р°СЏ.
  Future<UserProfile> ensure(UserProfile Function() factory) async {
    final existing = await get();
    if (existing != null) return existing;
    final created = factory();
    await save(created);
    return created;
  }
}
