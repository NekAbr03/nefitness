import 'package:sqflite/sqflite.dart';

import '../../core/drink_kind.dart';
import '../models/enums.dart';
import 'tables.dart';

/// Приводит старые записи к новой модели напитков.
///
/// До появления категории «Напитки» кола, кофе и энергетики сохранялись как
/// обычная еда в завтрак/перекус. Здесь мы один раз определяем их по названию
/// и переносим в «Напитки», а продуктам проставляем `drink_kind`.
Future<void> normalizeDrinkKinds(DatabaseExecutor db) async {
  final entries = await db.query(
    Tables.foodEntries,
    columns: ['id', 'name'],
    where: 'drink_kind IS NULL',
  );
  for (final row in entries) {
    final id = (row['id'] as num?)?.toInt();
    final name = row['name']?.toString() ?? '';
    if (id == null) continue;
    final kind = inferDrinkKind(name);
    if (kind == null) continue;
    await db.update(
      Tables.foodEntries,
      {'drink_kind': kind.code, 'meal_type': MealType.drinks.code},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // Уже размеченные напитки, но всё ещё лежащие в другом приёме пищи.
  await db.update(
    Tables.foodEntries,
    {'meal_type': MealType.drinks.code},
    where: "drink_kind IS NOT NULL AND meal_type != ?",
    whereArgs: [MealType.drinks.code],
  );

  final products = await db.query(
    Tables.foodProducts,
    columns: ['id', 'name'],
    where: 'drink_kind IS NULL',
  );
  for (final row in products) {
    final id = (row['id'] as num?)?.toInt();
    final name = row['name']?.toString() ?? '';
    if (id == null) continue;
    final kind = inferDrinkKind(name);
    if (kind == null) continue;
    await db.update(
      Tables.foodProducts,
      {'drink_kind': kind.code},
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
