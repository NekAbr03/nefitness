import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/enums.dart';
import '../data/models/food_entry.dart';
import '../data/models/food_product.dart';
import '../data/models/parsed_meal.dart';
import '../data/services/ai_food_parser.dart';
import '../data/services/open_food_facts_service.dart';
import 'app_providers.dart';
import 'dashboard_providers.dart';
import 'widget_providers.dart';

final aiFoodParserProvider = Provider<AiFoodParser>((ref) => AiFoodParser());

final openFoodFactsProvider = Provider<OpenFoodFactsService>(
  (ref) => OpenFoodFactsService(),
);

final todayEntriesProvider = FutureProvider<List<FoodEntry>>((ref) {
  final database = ref.watch(appDatabaseProvider);
  final day = ref.watch(selectedDayProvider);
  return database.entries.forDay(day);
});

/// Быстрое добавление: избранное сверху, дальше — недавние продукты.
/// Позволяет добавлять еду в один тап без отдельного экрана библиотеки.
final quickProductsProvider = FutureProvider<List<FoodProduct>>((ref) async {
  final database = ref.watch(appDatabaseProvider);
  final favorites = await database.products.favorites(limit: 8);
  final recent = await database.products.recent(limit: 12);

  final seen = <int>{};
  final result = <FoodProduct>[];
  for (final product in [...favorites, ...recent]) {
    final id = product.id;
    if (id == null) continue;
    if (seen.add(id)) result.add(product);
  }
  return result.take(12).toList(growable: false);
});

/// Все записи в базу из UI идут через этот класс: он же инвалидирует
/// зависимые провайдеры, чтобы дашборд не показывал старые цифры.
final foodActionsProvider = Provider<FoodActions>(FoodActions.new);

class FoodActions {
  FoodActions(this._ref);

  final Ref _ref;

  Future<FoodEntry> addParsedItem(
    ParsedFoodItem item, {
    required MealType mealType,
    FoodSource source = FoodSource.ai,
    DateTime? consumedAt,
  }) async {
    final database = _ref.read(appDatabaseProvider);
    final now = consumedAt ?? DateTime.now();
    final product = await database.products.save(
      item.toProduct(now: now, source: source),
    );
    final entry = await database.entries.insert(
      item.toEntry(
        mealType: mealType,
        consumedAt: now,
        source: source,
        productId: product.id,
      ),
    );
    final productId = product.id;
    if (productId != null) {
      await database.products.registerUsage(productId, at: now);
    }
    refresh();
    return entry;
  }

  Future<void> saveParsedMeal(
    ParsedMeal meal, {
    required MealType mealType,
    DateTime? consumedAt,
  }) async {
    for (final item in meal.items) {
      await addParsedItem(
        item,
        mealType: mealType,
        source: meal.source,
        consumedAt: consumedAt,
      );
    }
  }

  Future<void> quickAddProduct(
    FoodProduct product, {
    required MealType mealType,
    required double grams,
    DateTime? consumedAt,
  }) async {
    final database = _ref.read(appDatabaseProvider);
    final now = consumedAt ?? DateTime.now();
    final entry = FoodEntry.create(
      consumedAt: now,
      mealType: product.drinkKind == null ? mealType : MealType.drinks,
      name: product.name,
      brand: product.brand,
      barcode: product.barcode,
      grams: grams,
      facts: product.factsFor(grams),
      source: FoodSource.favorite,
      productId: product.id,
      drinkKind: product.drinkKind,
    );
    await database.entries.insert(entry);

    final id = product.id;
    if (id != null) {
      await database.products.registerUsage(id, at: now);
    }
    refresh();
  }

  Future<void> updateEntry(FoodEntry entry) async {
    await _ref.read(appDatabaseProvider).entries.update(entry);
    refresh();
  }

  Future<void> deleteEntry(int id) async {
    await _ref.read(appDatabaseProvider).entries.delete(id);
    refresh();
  }

  Future<void> setFavorite(
    FoodProduct product, {
    required bool isFavorite,
  }) async {
    final id = product.id;
    if (id == null) return;
    await _ref
        .read(appDatabaseProvider)
        .products
        .setFavorite(id, isFavorite: isFavorite);
    refresh();
  }

  void refresh() {
    _ref.invalidate(todayEntriesProvider);
    _ref.invalidate(quickProductsProvider);
    _ref.invalidate(dashboardProvider);
    _ref.invalidate(dailyNutritionProvider);
    unawaited(_ref.read(widgetServiceProvider).update());
  }
}
