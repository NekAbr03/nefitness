import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/enums.dart';
import '../models/food_product.dart';
import '../models/nutrition_facts.dart';

class OpenFoodFactsException implements Exception {
  OpenFoodFactsException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Прямой запрос к открытой базе OpenFoodFacts: штрихкод не тратит токены LLM.
class OpenFoodFactsService {
  OpenFoodFactsService({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  static const String _userAgent =
      'Recomp/1.0 (Android; local-first nutrition tracker)';

  /// Возвращает продукт или null, если штрихкода нет в базе.
  Future<FoodProduct?> fetchByBarcode(String barcode) async {
    final code = barcode.trim();
    if (code.isEmpty) return null;

    final uri =
        Uri.https('world.openfoodfacts.org', '/api/v2/product/$code.json', {
          'fields':
              'code,product_name,product_name_ru,generic_name,brands,'
              'serving_quantity,quantity,categories,nutriments',
        });

    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {'User-Agent': _userAgent, 'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 25));
    } catch (_) {
      throw OpenFoodFactsException(
        'Нет связи с OpenFoodFacts. Проверьте интернет.',
      );
    }

    if (response.statusCode == 404) return null;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw OpenFoodFactsException(
        'OpenFoodFacts ответил HTTP ${response.statusCode}.',
      );
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      );
    } catch (_) {
      throw OpenFoodFactsException('OpenFoodFacts вернул некорректный JSON.');
    }

    if (decoded is! Map<String, dynamic>) return null;
    if (decoded['status'] != 1) return null;

    final product = decoded['product'];
    if (product is! Map<String, dynamic>) return null;

    final nutriments = product['nutriments'];
    final nutrients = nutriments is Map<String, dynamic>
        ? nutriments
        : const <String, dynamic>{};

    final kcal = _kcalPer100(nutrients);
    if (kcal == null || kcal <= 0) return null;

    final name = _firstNonEmpty([
      product['product_name_ru'],
      product['product_name'],
      product['generic_name'],
    ]);
    final brand = _firstBrand(product['brands']);
    final serving = _toDouble(product['serving_quantity']);
    final drinkKind = _inferDrinkKind(product, name);
    final now = DateTime.now();

    return FoodProduct(
      barcode: code,
      name: name ?? 'Продукт $code',
      brand: brand,
      per100: NutritionFacts(
        kcal: kcal,
        proteinG: _toDouble(nutrients['proteins_100g']) ?? 0,
        fatG: _toDouble(nutrients['fat_100g']) ?? 0,
        carbsG: _toDouble(nutrients['carbohydrates_100g']) ?? 0,
        fiberG: _toDouble(nutrients['fiber_100g']) ?? 0,
      ),
      defaultGrams: serving == null || serving <= 0
          ? (drinkKind == null ? FoodProduct.defaultPortionGrams : 250)
          : serving.clamp(1, 2000).toDouble(),
      drinkKind: drinkKind,
      source: FoodSource.barcode,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Определяет напиток по категориям/названию OpenFoodFacts.
  ///
  /// OFF не отдаёт «это напиток» отдельным флагом, поэтому смотрим на
  /// категории и название. Для сомнительных случаев (торт «со вкусом колы»)
  /// лучше не угадывать и оставить обычным продуктом.
  DrinkKind? _inferDrinkKind(Map<String, dynamic> product, String? name) {
    final categories = product['categories']?.toString().toLowerCase() ?? '';
    final text = '$categories ${name?.toLowerCase() ?? ''}';
    if (text.isEmpty) return null;

    bool hasAny(List<String> words) {
      for (final word in words) {
        final pattern = RegExp(
          '(^|[^a-zа-яё0-9])${RegExp.escape(word)}([^a-zа-яё0-9]|\$)',
          caseSensitive: false,
          unicode: true,
        );
        if (pattern.hasMatch(text)) return true;
      }
      return false;
    }

    if (hasAny(const ['water', 'waters', 'вода', 'воды'])) {
      return DrinkKind.water;
    }
    if (hasAny(const ['coffee', 'coffees', 'кофе', 'espresso', 'latte'])) {
      return DrinkKind.coffee;
    }
    if (hasAny(const ['tea', 'teas', 'чай', 'чая'])) return DrinkKind.tea;
    if (hasAny(const ['juice', 'juices', 'сок', 'соки', 'nectar', 'нектар'])) {
      return DrinkKind.juice;
    }
    if (hasAny(const [
          'soda',
          'sodas',
          'cola',
          'colas',
          'кола',
          'лимонад',
          'lemonade',
          'sprite',
          'fanta',
          'pepsi',
          'газировка',
          'газированный',
          'газированная',
        ]) ||
        text.contains('газиров')) {
      return DrinkKind.soda;
    }
    if (hasAny(const [
      'beer',
      'beers',
      'пиво',
      'wine',
      'wines',
      'вино',
      'vodka',
      'водка',
      'whisky',
      'whiskey',
      'виски',
      'alcohol',
      'алкоголь',
    ])) {
      return DrinkKind.alcohol;
    }
    if (hasAny(const [
      'drink',
      'drinks',
      'beverage',
      'beverages',
      'напиток',
      'напитки',
      'напитков',
    ])) {
      return DrinkKind.other;
    }
    return null;
  }

  double? _kcalPer100(Map<String, dynamic> nutrients) {
    final direct =
        _toDouble(nutrients['energy-kcal_100g']) ??
        _toDouble(nutrients['energy-kcal']);
    if (direct != null && direct > 0) return direct;

    final kilojoules =
        _toDouble(nutrients['energy_100g']) ?? _toDouble(nutrients['energy']);
    if (kilojoules != null && kilojoules > 0) {
      return kilojoules / 4.184;
    }
    return null;
  }

  String? _firstNonEmpty(List<Object?> values) {
    for (final value in values) {
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }

  String? _firstBrand(Object? value) {
    if (value is! String) return null;
    final first = value.split(',').first.trim();
    return first.isEmpty ? null : first;
  }

  double? _toDouble(Object? value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    if (value is String) {
      return double.tryParse(value.replaceAll(',', '.').trim());
    }
    return null;
  }
}
