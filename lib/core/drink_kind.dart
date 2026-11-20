import '../data/models/enums.dart';

/// Определяет вид напитка по названию или категориям.
///
/// Проверяем слова целиком, а не подстроки: «шоколад» не должен стать колой,
/// а «кофейный торт» — кофе.
DrinkKind? inferDrinkKind(String text) {
  final normalized = text.toLowerCase();
  if (normalized.trim().isEmpty) return null;

  bool hasAny(List<String> words) {
    for (final word in words) {
      final pattern = RegExp(
        '(^|[^a-zа-яё0-9])${RegExp.escape(word)}([^a-zа-яё0-9]|\$)',
        caseSensitive: false,
        unicode: true,
      );
      if (pattern.hasMatch(normalized)) return true;
    }
    return false;
  }

  if (hasAny(const ['water', 'waters', 'вода', 'воды'])) {
    return DrinkKind.water;
  }
  if (hasAny(const [
    'coffee',
    'coffees',
    'кофе',
    'espresso',
    'latte',
    'капучино',
    'латте',
  ])) {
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
      normalized.contains('газиров')) {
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
    'энергетик',
    'энергетический',
  ])) {
    return DrinkKind.other;
  }
  return null;
}
