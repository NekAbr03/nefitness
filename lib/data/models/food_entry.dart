import 'package:flutter/foundation.dart';

import '../../core/day_key.dart';
import 'enums.dart';
import 'map_codec.dart';
import 'nutrition_facts.dart';

/// Съеденная позиция дневника.
///
/// КБЖУ хранится «снимком» на момент записи: если продукт в библиотеке потом
/// изменят, история дня не поедет. Ссылка на продукт нужна только для
/// статистики частоты.
@immutable
class FoodEntry {
  const FoodEntry({
    this.id,
    required this.day,
    required this.consumedAt,
    required this.mealType,
    required this.name,
    this.brand,
    this.barcode,
    required this.grams,
    required this.facts,
    this.source = FoodSource.manual,
    this.productId,
    this.photoPath,
    required this.createdAt,
  });

  factory FoodEntry.create({
    int? id,
    required DateTime consumedAt,
    required MealType mealType,
    required String name,
    String? brand,
    String? barcode,
    required double grams,
    required NutritionFacts facts,
    FoodSource source = FoodSource.manual,
    int? productId,
    String? photoPath,
    DateTime? createdAt,
  }) {
    return FoodEntry(
      id: id,
      day: dayKey(consumedAt),
      consumedAt: consumedAt,
      mealType: mealType,
      name: name,
      brand: brand,
      barcode: barcode,
      grams: grams,
      facts: facts,
      source: source,
      productId: productId,
      photoPath: photoPath,
      createdAt: createdAt ?? consumedAt,
    );
  }

  static const Object _unset = Object();

  final int? id;
  final String day;
  final DateTime consumedAt;
  final MealType mealType;
  final String name;
  final String? brand;
  final String? barcode;
  final double grams;
  final NutritionFacts facts;
  final FoodSource source;
  final int? productId;
  final String? photoPath;
  final DateTime createdAt;

  double get kcal => facts.kcal;

  /// Пересчёт существующей записи под новый вес порции.
  FoodEntry withGrams(double nextGrams) {
    if (nextGrams == grams || grams <= 0) return this;
    final factor = nextGrams / grams;
    return copyWith(grams: nextGrams, facts: facts.scaled(factor));
  }

  FoodEntry copyWith({
    int? id,
    DateTime? consumedAt,
    MealType? mealType,
    String? name,
    Object? brand = _unset,
    Object? barcode = _unset,
    double? grams,
    NutritionFacts? facts,
    FoodSource? source,
    Object? productId = _unset,
    Object? photoPath = _unset,
    DateTime? createdAt,
  }) {
    final nextConsumedAt = consumedAt ?? this.consumedAt;
    return FoodEntry(
      id: id ?? this.id,
      day: dayKey(nextConsumedAt),
      consumedAt: nextConsumedAt,
      mealType: mealType ?? this.mealType,
      name: name ?? this.name,
      brand: identical(brand, _unset) ? this.brand : brand as String?,
      barcode: identical(barcode, _unset) ? this.barcode : barcode as String?,
      grams: grams ?? this.grams,
      facts: facts ?? this.facts,
      source: source ?? this.source,
      productId: identical(productId, _unset)
          ? this.productId
          : asIntOrNull(productId),
      photoPath: identical(photoPath, _unset)
          ? this.photoPath
          : photoPath as String?,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap({bool includeId = false}) => {
    if (includeId && id != null) 'id': id,
    'day': day,
    'consumed_at': dateToMs(consumedAt),
    'meal_type': mealType.code,
    'name': name,
    'brand': brand,
    'barcode': barcode,
    'grams': grams,
    'kcal': facts.kcal,
    'protein_g': facts.proteinG,
    'fat_g': facts.fatG,
    'carbs_g': facts.carbsG,
    'fiber_g': facts.fiberG,
    'source': source.code,
    'product_id': productId,
    'photo_path': photoPath,
    'created_at': dateToMs(createdAt),
  };

  factory FoodEntry.fromMap(Map<String, Object?> map) {
    final consumedAt = dateFrom(map['consumed_at']);
    return FoodEntry(
      id: intOrNull(map['id']),
      day: stringOrNull(map['day']) ?? dayKey(consumedAt),
      consumedAt: consumedAt,
      mealType: MealType.fromCode(stringOrNull(map['meal_type'])),
      name: stringOrNull(map['name']) ?? 'Без названия',
      brand: stringOrNull(map['brand']),
      barcode: stringOrNull(map['barcode']),
      grams: doubleOr(map['grams']),
      facts: NutritionFacts(
        kcal: doubleOr(map['kcal']),
        proteinG: doubleOr(map['protein_g']),
        fatG: doubleOr(map['fat_g']),
        carbsG: doubleOr(map['carbs_g']),
        fiberG: doubleOr(map['fiber_g']),
      ),
      source: FoodSource.fromCode(stringOrNull(map['source'])),
      productId: intOrNull(map['product_id']),
      photoPath: stringOrNull(map['photo_path']),
      createdAt: dateOrNull(map['created_at']) ?? consumedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FoodEntry &&
          other.id == id &&
          other.day == day &&
          other.consumedAt == consumedAt &&
          other.mealType == mealType &&
          other.name == name &&
          other.brand == brand &&
          other.barcode == barcode &&
          other.grams == grams &&
          other.facts == facts &&
          other.source == source &&
          other.productId == productId &&
          other.photoPath == photoPath &&
          other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(
    id,
    day,
    consumedAt,
    mealType,
    name,
    brand,
    barcode,
    grams,
    facts,
    source,
    productId,
    photoPath,
    createdAt,
  );
}
