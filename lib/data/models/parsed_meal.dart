import 'package:flutter/foundation.dart';

import 'enums.dart';
import 'food_entry.dart';
import 'food_product.dart';
import 'nutrition_facts.dart';

/// Позиция, которую вернул AI-парсер или OpenFoodFacts.
///
/// Хранит КБЖУ именно для указанной граммовки: при правке веса в предпросмотре
/// всё пересчитывается пропорционально.
@immutable
class ParsedFoodItem {
  const ParsedFoodItem({
    required this.name,
    this.brand,
    this.barcode,
    required this.grams,
    required this.facts,
    this.drinkKind,
  });

  factory ParsedFoodItem.fromProduct(FoodProduct product, {double? grams}) {
    final portion = grams ?? product.defaultGrams;
    return ParsedFoodItem(
      name: product.name,
      brand: product.brand,
      barcode: product.barcode,
      grams: portion,
      facts: product.factsFor(portion),
      drinkKind: product.drinkKind,
    );
  }

  final String name;
  final String? brand;
  final String? barcode;
  final double grams;
  final NutritionFacts facts;

  /// Для напитка — его вид; [grams] тогда означает объём в мл.
  final DrinkKind? drinkKind;

  bool get isDrink => drinkKind != null;

  /// Плотность калорий — нужна, чтобы показать «сколько будет при 150 г».
  double get kcalPerGram => grams <= 0 ? 0 : facts.kcal / grams;

  /// Пересчёт под новую граммовку.
  ParsedFoodItem withGrams(double nextGrams) {
    if (nextGrams <= 0) {
      return ParsedFoodItem(
        name: name,
        brand: brand,
        barcode: barcode,
        grams: 0,
        facts: NutritionFacts.zero,
        drinkKind: drinkKind,
      );
    }
    if (grams <= 0) {
      return ParsedFoodItem(
        name: name,
        brand: brand,
        barcode: barcode,
        grams: nextGrams,
        facts: facts,
        drinkKind: drinkKind,
      );
    }
    return ParsedFoodItem(
      name: name,
      brand: brand,
      barcode: barcode,
      grams: nextGrams,
      facts: facts.scaled(nextGrams / grams),
      drinkKind: drinkKind,
    );
  }

  /// Ценность на 100 г для библиотеки продуктов.
  FoodProduct toProduct({DateTime? now, FoodSource source = FoodSource.ai}) {
    final stamp = now ?? DateTime.now();
    final per100 = grams <= 0 ? facts : facts.scaled(100 / grams);
    return FoodProduct(
      barcode: barcode,
      name: name,
      brand: brand,
      per100: per100,
      defaultGrams: grams <= 0 ? FoodProduct.defaultPortionGrams : grams,
      drinkKind: drinkKind,
      source: source,
      createdAt: stamp,
      updatedAt: stamp,
    );
  }

  FoodEntry toEntry({
    required MealType mealType,
    required DateTime consumedAt,
    FoodSource source = FoodSource.ai,
    int? productId,
    String? photoPath,
  }) {
    return FoodEntry.create(
      consumedAt: consumedAt,
      mealType: drinkKind == null ? mealType : MealType.drinks,
      name: name,
      brand: brand,
      barcode: barcode,
      grams: grams,
      facts: facts,
      source: source,
      productId: productId,
      photoPath: photoPath,
      drinkKind: drinkKind,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ParsedFoodItem &&
          other.name == name &&
          other.brand == brand &&
          other.barcode == barcode &&
          other.grams == grams &&
          other.facts == facts &&
          other.drinkKind == drinkKind;

  @override
  int get hashCode =>
      Object.hash(name, brand, barcode, grams, facts, drinkKind);
}

/// Результат распознавания: список позиций плюс короткий совет по балансу дня.
@immutable
class ParsedMeal {
  const ParsedMeal({
    required this.items,
    this.advice,
    this.source = FoodSource.ai,
  });

  static const ParsedMeal empty = ParsedMeal(items: []);

  final List<ParsedFoodItem> items;
  final String? advice;
  final FoodSource source;

  bool get isEmpty => items.isEmpty;

  int get itemCount => items.length;

  NutritionFacts get totals =>
      items.fold(NutritionFacts.zero, (sum, item) => sum + item.facts);

  ParsedMeal copyWith({
    List<ParsedFoodItem>? items,
    String? advice,
    FoodSource? source,
  }) {
    return ParsedMeal(
      items: items ?? this.items,
      advice: advice ?? this.advice,
      source: source ?? this.source,
    );
  }
}
