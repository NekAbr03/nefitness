import 'package:sqflite/sqflite.dart';

import '../../models/daily_nutrition_totals.dart';
import '../../models/enums.dart';
import '../../models/food_entry.dart';
import '../../models/nutrition_facts.dart';
import '../tables.dart';

/// Р”РЅРµРІРЅРёРє РїРёС‚Р°РЅРёСЏ: Р·Р°РїРёСЃРё Р·Р° РґРµРЅСЊ, СЃСѓРјРјС‹ РљР‘Р–РЈ, РїР°С‡РµС‡РЅР°СЏ РІСЃС‚Р°РІРєР° РёР· AI-РїР°СЂСЃРµСЂР°.
class FoodEntryDao {
  FoodEntryDao(this._db);

  final Database _db;

  Future<FoodEntry> insert(FoodEntry entry) async {
    final id = await _db.insert(Tables.foodEntries, entry.toMap());
    return entry.copyWith(id: id);
  }

  /// РЎРѕС…СЂР°РЅСЏРµС‚ РЅРµСЃРєРѕР»СЊРєРѕ СЂР°СЃРїРѕР·РЅР°РЅРЅС‹С… Р±Р»СЋРґ РѕРґРЅРѕР№ С‚СЂР°РЅР·Р°РєС†РёРµР№: Р»РёР±Рѕ РІСЃС‘, Р»РёР±Рѕ
  /// РЅРёС‡РµРіРѕ вЂ” С‡Р°СЃС‚РёС‡РЅРѕ Р·Р°РїРёСЃР°РЅРЅС‹Р№ РїСЂРёС‘Рј РїРёС‰Рё С…СѓР¶Рµ, С‡РµРј РѕС€РёР±РєР° РІРІРѕРґР°.
  Future<List<FoodEntry>> insertAll(Iterable<FoodEntry> entries) async {
    final pending = entries.toList(growable: false);
    if (pending.isEmpty) return const <FoodEntry>[];

    final inserted = <FoodEntry>[];
    await _db.transaction((txn) async {
      for (final entry in pending) {
        final id = await txn.insert(Tables.foodEntries, entry.toMap());
        inserted.add(entry.copyWith(id: id));
      }
    });
    return inserted;
  }

  Future<void> update(FoodEntry entry) async {
    final id = entry.id;
    if (id == null) {
      throw ArgumentError(
        'РќРµР»СЊР·СЏ РѕР±РЅРѕРІРёС‚СЊ Р·Р°РїРёСЃСЊ Р±РµР· id',
      );
    }
    await _db.update(
      Tables.foodEntries,
      entry.toMap(),
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> delete(int id) async {
    await _db.delete(Tables.foodEntries, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<FoodEntry>> forDay(String day) async {
    final rows = await _db.query(
      Tables.foodEntries,
      where: 'day = ?',
      whereArgs: [day],
      orderBy: 'consumed_at ASC, id ASC',
    );
    return rows.map(FoodEntry.fromMap).toList(growable: false);
  }

  Future<List<FoodEntry>> between(String fromDay, String toDay) async {
    final rows = await _db.query(
      Tables.foodEntries,
      where: 'day BETWEEN ? AND ?',
      whereArgs: [fromDay, toDay],
      orderBy: 'consumed_at ASC',
    );
    return rows.map(FoodEntry.fromMap).toList(growable: false);
  }

  /// Напитки за день в порядке добавления.
  Future<List<FoodEntry>> drinksForDay(String day) async {
    final rows = await _db.query(
      Tables.foodEntries,
      where: 'day = ? AND drink_kind IS NOT NULL',
      whereArgs: [day],
      orderBy: 'consumed_at ASC, id ASC',
    );
    return rows.map(FoodEntry.fromMap).toList(growable: false);
  }

  /// Выпитая вода за день в миллилитрах — для карточки и виджета.
  Future<double> waterMlForDay(String day) async {
    final result = await _db.rawQuery(
      '''
      SELECT COALESCE(SUM(grams), 0) AS ml
      FROM ${Tables.foodEntries}
      WHERE day = ? AND drink_kind = ?
      ''',
      [day, DrinkKind.water.code],
    );
    return (result.first['ml'] as num?)?.toDouble() ?? 0;
  }

  Future<List<FoodEntry>> lastForProduct(int productId, {int limit = 3}) async {
    final rows = await _db.query(
      Tables.foodEntries,
      where: 'product_id = ?',
      whereArgs: [productId],
      orderBy: 'consumed_at DESC',
      limit: limit,
    );
    return rows.map(FoodEntry.fromMap).toList(growable: false);
  }

  Future<int> countForDay(String day) async {
    final result = await _db.rawQuery(
      'SELECT COUNT(*) FROM ${Tables.foodEntries} WHERE day = ?',
      [day],
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// РЎСѓРјРјС‹ Р·Р° РґРµРЅСЊ РѕРґРЅРёРј Р·Р°РїСЂРѕСЃРѕРј: GROUP BY РїРѕ РїСЂРёС‘РјСѓ РїРёС‰Рё.
  Future<DailyNutritionTotals> totalsForDay(String day) async {
    final rows = await _db.rawQuery(
      '''
      SELECT meal_type,
             COUNT(*) AS entry_count,
             SUM(kcal) AS kcal,
             SUM(protein_g) AS protein_g,
             SUM(fat_g) AS fat_g,
             SUM(carbs_g) AS carbs_g,
             SUM(fiber_g) AS fiber_g
      FROM ${Tables.foodEntries}
      WHERE day = ?
      GROUP BY meal_type
      ''',
      [day],
    );

    var totals = NutritionFacts.zero;
    var entryCount = 0;
    final byMeal = <MealType, NutritionFacts>{};

    for (final row in rows) {
      final meal = MealType.fromCode(row['meal_type'] as String?);
      final facts = NutritionFacts(
        kcal: (row['kcal'] as num?)?.toDouble() ?? 0,
        proteinG: (row['protein_g'] as num?)?.toDouble() ?? 0,
        fatG: (row['fat_g'] as num?)?.toDouble() ?? 0,
        carbsG: (row['carbs_g'] as num?)?.toDouble() ?? 0,
        fiberG: (row['fiber_g'] as num?)?.toDouble() ?? 0,
      );
      byMeal.update(meal, (value) => value + facts, ifAbsent: () => facts);
      totals = totals + facts;
      entryCount += (row['entry_count'] as num?)?.toInt() ?? 0;
    }

    return DailyNutritionTotals(
      day: day,
      totals: totals,
      byMeal: Map.unmodifiable(byMeal),
      entryCount: entryCount,
    );
  }

  /// РљР°Р»РѕСЂРёРё Рё Р±РµР»РѕРє РїРѕ РґРЅСЏРј Р·Р° РїРµСЂРёРѕРґ вЂ” РґР»СЏ РіСЂР°С„РёРєР° С‚СЂРµРЅРґР° РЅР° СЌРєСЂР°РЅРµ РїСЂРѕРіСЂРµСЃСЃР°.
  Future<List<DailyNutritionTotals>> totalsForRange(
    String fromDay,
    String toDay,
  ) async {
    final rows = await _db.rawQuery(
      '''
      SELECT day, meal_type,
             COUNT(*) AS entry_count,
             SUM(kcal) AS kcal,
             SUM(protein_g) AS protein_g,
             SUM(fat_g) AS fat_g,
             SUM(carbs_g) AS carbs_g,
             SUM(fiber_g) AS fiber_g
      FROM ${Tables.foodEntries}
      WHERE day BETWEEN ? AND ?
      GROUP BY day, meal_type
      ORDER BY day ASC
      ''',
      [fromDay, toDay],
    );

    final totalsByDay = <String, NutritionFacts>{};
    final mealsByDay = <String, Map<MealType, NutritionFacts>>{};
    final countsByDay = <String, int>{};

    for (final row in rows) {
      final day = row['day'] as String? ?? '';
      final meal = MealType.fromCode(row['meal_type'] as String?);
      final facts = NutritionFacts(
        kcal: (row['kcal'] as num?)?.toDouble() ?? 0,
        proteinG: (row['protein_g'] as num?)?.toDouble() ?? 0,
        fatG: (row['fat_g'] as num?)?.toDouble() ?? 0,
        carbsG: (row['carbs_g'] as num?)?.toDouble() ?? 0,
        fiberG: (row['fiber_g'] as num?)?.toDouble() ?? 0,
      );

      totalsByDay.update(day, (value) => value + facts, ifAbsent: () => facts);
      countsByDay.update(
        day,
        (value) => value + ((row['entry_count'] as num?)?.toInt() ?? 0),
        ifAbsent: () => (row['entry_count'] as num?)?.toInt() ?? 0,
      );
      final meals = mealsByDay.putIfAbsent(
        day,
        () => <MealType, NutritionFacts>{},
      );
      meals.update(meal, (value) => value + facts, ifAbsent: () => facts);
    }

    final days = totalsByDay.keys.toList()..sort();
    return [
      for (final day in days)
        DailyNutritionTotals(
          day: day,
          totals: totalsByDay[day] ?? NutritionFacts.zero,
          byMeal: Map.unmodifiable(mealsByDay[day] ?? const {}),
          entryCount: countsByDay[day] ?? 0,
        ),
    ];
  }
}
