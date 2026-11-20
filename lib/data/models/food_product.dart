import 'package:flutter/foundation.dart';

import '../../core/drink_kind.dart';
import 'enums.dart';
import 'map_codec.dart';
import 'nutrition_facts.dart';

/// Продукт в локальной библиотеке: «на 100 г» + удобная порция по умолчанию.
///
/// Сюда же попадают продукты из OpenFoodFacts (по штрихкоду) и всё, что
/// сохранили после AI-распознавания, — чтобы в следующий раз добавлять в один
/// тап из избранного.
@immutable
class FoodProduct {
  const FoodProduct({
    this.id,
    this.barcode,
    required this.name,
    this.brand,
    required this.per100,
    this.defaultGrams = defaultPortionGrams,
    this.drinkKind,
    this.isFavorite = false,
    this.useCount = 0,
    this.lastUsedAt,
    this.source = FoodSource.manual,
    required this.createdAt,
    required this.updatedAt,
  });

  static const double defaultPortionGrams = 100;

  static const Object _unset = Object();

  final int? id;
  final String? barcode;
  final String name;
  final String? brand;

  /// Пищевая ценность на 100 г продукта.
  final NutritionFacts per100;

  final double defaultGrams;

  /// Для напитка — вид; [per100] тогда на 100 мл, [defaultGrams] — мл.
  final DrinkKind? drinkKind;

  final bool isFavorite;
  final int useCount;
  final DateTime? lastUsedAt;
  final FoodSource source;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Ценность конкретной порции в граммах.
  NutritionFacts factsFor(double grams) {
    if (grams <= 0) return NutritionFacts.zero;
    return per100.scaled(grams / 100);
  }

  /// Сколько граммов нужно, чтобы получить [kcal] калорий.
  double gramsForKcal(double kcal) {
    if (per100.kcal <= 0) return defaultGrams;
    return kcal / per100.kcal * 100;
  }

  FoodProduct copyWith({
    int? id,
    Object? barcode = _unset,
    String? name,
    Object? brand = _unset,
    NutritionFacts? per100,
    double? defaultGrams,
    Object? drinkKind = _unset,
    bool? isFavorite,
    int? useCount,
    Object? lastUsedAt = _unset,
    FoodSource? source,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return FoodProduct(
      id: id ?? this.id,
      barcode: identical(barcode, _unset) ? this.barcode : barcode as String?,
      name: name ?? this.name,
      brand: identical(brand, _unset) ? this.brand : brand as String?,
      per100: per100 ?? this.per100,
      defaultGrams: defaultGrams ?? this.defaultGrams,
      drinkKind: identical(drinkKind, _unset)
          ? this.drinkKind
          : drinkKind as DrinkKind?,
      isFavorite: isFavorite ?? this.isFavorite,
      useCount: useCount ?? this.useCount,
      lastUsedAt: identical(lastUsedAt, _unset)
          ? this.lastUsedAt
          : lastUsedAt as DateTime?,
      source: source ?? this.source,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap({bool includeId = false}) => {
    if (includeId && id != null) 'id': id,
    'barcode': barcode,
    'name': name,
    'brand': brand,
    'kcal_per_100g': per100.kcal,
    'protein_per_100g': per100.proteinG,
    'fat_per_100g': per100.fatG,
    'carbs_per_100g': per100.carbsG,
    'fiber_per_100g': per100.fiberG,
    'default_grams': defaultGrams,
    'drink_kind': drinkKind?.code,
    'is_favorite': boolToInt(isFavorite),
    'use_count': useCount,
    'last_used_at': dateToMsOrNull(lastUsedAt),
    'source': source.code,
    'created_at': dateToMs(createdAt),
    'updated_at': dateToMs(updatedAt),
  };

  factory FoodProduct.fromMap(Map<String, Object?> map) {
    final name = stringOrNull(map['name']) ?? 'Без названия';
    return FoodProduct(
      id: intOrNull(map['id']),
      barcode: stringOrNull(map['barcode']),
      name: name,
      brand: stringOrNull(map['brand']),
      per100: NutritionFacts(
        kcal: doubleOr(map['kcal_per_100g']),
        proteinG: doubleOr(map['protein_per_100g']),
        fatG: doubleOr(map['fat_per_100g']),
        carbsG: doubleOr(map['carbs_per_100g']),
        fiberG: doubleOr(map['fiber_per_100g']),
      ),
      defaultGrams: doubleOr(map['default_grams'], defaultPortionGrams),
      drinkKind:
          DrinkKind.tryFromCode(stringOrNull(map['drink_kind'])) ??
          inferDrinkKind(name),
      isFavorite: boolFrom(map['is_favorite']),
      useCount: intOr(map['use_count']),
      lastUsedAt: dateOrNull(map['last_used_at']),
      source: FoodSource.fromCode(stringOrNull(map['source'])),
      createdAt: dateFrom(map['created_at']),
      updatedAt: dateFrom(map['updated_at']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FoodProduct &&
          other.id == id &&
          other.barcode == barcode &&
          other.name == name &&
          other.brand == brand &&
          other.per100 == per100 &&
          other.defaultGrams == defaultGrams &&
          other.drinkKind == drinkKind &&
          other.isFavorite == isFavorite &&
          other.useCount == useCount &&
          other.lastUsedAt == lastUsedAt &&
          other.source == source &&
          other.createdAt == createdAt &&
          other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(
    id,
    barcode,
    name,
    brand,
    per100,
    defaultGrams,
    drinkKind,
    isFavorite,
    useCount,
    lastUsedAt,
    source,
    createdAt,
    updatedAt,
  );
}
