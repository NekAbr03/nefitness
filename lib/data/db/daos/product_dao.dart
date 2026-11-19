import 'package:sqflite/sqflite.dart';

import '../../models/food_product.dart';
import '../tables.dart';

/// Р‘РёР±Р»РёРѕС‚РµРєР° РїСЂРѕРґСѓРєС‚РѕРІ: РёР·Р±СЂР°РЅРЅРѕРµ, С‡Р°СЃС‚С‹Рµ, РїРѕРёСЃРє Рё С€С‚СЂРёС…РєРѕРґС‹.
class ProductDao {
  ProductDao(this._db);

  final Database _db;

  /// Р’СЃС‚Р°РІР»СЏРµС‚ РЅРѕРІС‹Р№ РїСЂРѕРґСѓРєС‚ РёР»Рё РѕР±РЅРѕРІР»СЏРµС‚ СЃСѓС‰РµСЃС‚РІСѓСЋС‰РёР№.
  ///
  /// Р•СЃР»Рё Сѓ РїСЂРѕРґСѓРєС‚Р° РµСЃС‚СЊ С€С‚СЂРёС…РєРѕРґ Рё С‚Р°РєРѕР№ СѓР¶Рµ Р»РµР¶РёС‚ РІ Р±РёР±Р»РёРѕС‚РµРєРµ, Р·Р°РїРёСЃСЊ
  /// РѕР±РЅРѕРІР»СЏРµС‚СЃСЏ (id Рё СЃС‡С‘С‚С‡РёРє РёСЃРїРѕР»СЊР·РѕРІР°РЅРёСЏ СЃРѕС…СЂР°РЅСЏСЋС‚СЃСЏ), Р° РЅРµ РґСѓР±Р»РёСЂСѓРµС‚СЃСЏ.
  Future<FoodProduct> save(FoodProduct product) async {
    final now = DateTime.now();
    final id = product.id;

    if (id != null) {
      final updated = product.copyWith(updatedAt: now);
      await _db.update(
        Tables.foodProducts,
        updated.toMap(),
        where: 'id = ?',
        whereArgs: [id],
      );
      return updated;
    }

    final barcode = product.barcode;
    if (barcode != null && barcode.isNotEmpty) {
      final existing = await findByBarcode(barcode);
      if (existing != null) {
        final merged = existing.copyWith(
          name: product.name,
          brand: product.brand,
          per100: product.per100,
          defaultGrams: product.defaultGrams,
          source: product.source,
          updatedAt: now,
        );
        await _db.update(
          Tables.foodProducts,
          merged.toMap(),
          where: 'id = ?',
          whereArgs: [existing.id],
        );
        return merged;
      }
    }

    final insertedId = await _db.insert(Tables.foodProducts, product.toMap());
    return product.copyWith(id: insertedId);
  }

  Future<FoodProduct?> byId(int id) async {
    final rows = await _db.query(
      Tables.foodProducts,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return FoodProduct.fromMap(rows.first);
  }

  Future<FoodProduct?> findByBarcode(String barcode) async {
    final rows = await _db.query(
      Tables.foodProducts,
      where: 'barcode = ?',
      whereArgs: [barcode],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return FoodProduct.fromMap(rows.first);
  }

  Future<List<FoodProduct>> favorites({int limit = 20}) async {
    final rows = await _db.query(
      Tables.foodProducts,
      where: 'is_favorite = 1',
      orderBy: 'use_count DESC, name COLLATE NOCASE ASC',
      limit: limit,
    );
    return rows.map(FoodProduct.fromMap).toList(growable: false);
  }

  Future<List<FoodProduct>> recent({int limit = 20}) async {
    final rows = await _db.query(
      Tables.foodProducts,
      orderBy: 'last_used_at IS NULL ASC, last_used_at DESC, use_count DESC',
      limit: limit,
    );
    return rows.map(FoodProduct.fromMap).toList(growable: false);
  }

  /// РџРѕРёСЃРє РїРѕ РЅР°Р·РІР°РЅРёСЋ Рё Р±СЂРµРЅРґСѓ. РџСѓСЃС‚РѕР№ Р·Р°РїСЂРѕСЃ РѕС‚РґР°С‘С‚ РїРѕСЃР»РµРґРЅРёРµ РїСЂРѕРґСѓРєС‚С‹.
  Future<List<FoodProduct>> search(String query, {int limit = 30}) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return recent(limit: limit);

    final pattern = '%${_escapeLike(trimmed)}%';
    final rows = await _db.rawQuery(
      '''
      SELECT * FROM ${Tables.foodProducts}
      WHERE name LIKE ? ESCAPE '\\' OR brand LIKE ? ESCAPE '\\'
      ORDER BY is_favorite DESC, use_count DESC, name COLLATE NOCASE ASC
      LIMIT ?
      ''',
      [pattern, pattern, limit],
    );
    return rows.map(FoodProduct.fromMap).toList(growable: false);
  }

  /// РћС‚РјРµС‡Р°РµС‚ РёСЃРїРѕР»СЊР·РѕРІР°РЅРёРµ: СЂР°СЃС‚С‘С‚ РІРµСЃ РїСЂРѕРґСѓРєС‚Р° РІ СЃРїРёСЃРєРµ В«С‡Р°СЃС‚С‹РµВ».
  Future<void> registerUsage(int productId, {DateTime? at}) async {
    final stamp = at ?? DateTime.now();
    await _db.rawUpdate(
      'UPDATE ${Tables.foodProducts} '
      'SET use_count = use_count + 1, last_used_at = ?, updated_at = ? '
      'WHERE id = ?',
      [stamp.millisecondsSinceEpoch, stamp.millisecondsSinceEpoch, productId],
    );
  }

  Future<void> setFavorite(int productId, {required bool isFavorite}) async {
    await _db.update(
      Tables.foodProducts,
      {
        'is_favorite': isFavorite ? 1 : 0,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [productId],
    );
  }

  Future<void> delete(int id) async {
    await _db.delete(Tables.foodProducts, where: 'id = ?', whereArgs: [id]);
  }

  Future<int> count() async {
    final result = await _db.rawQuery(
      'SELECT COUNT(*) FROM ${Tables.foodProducts}',
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  static String _escapeLike(String value) => value
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');
}
