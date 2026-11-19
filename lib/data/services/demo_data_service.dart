import '../../core/day_key.dart';
import '../db/app_database.dart';
import '../models/enums.dart';
import '../models/food_entry.dart';
import '../models/nutrition_facts.dart';

/// Тестовые дни питания из дневника клиента (6–9 сентября 2026).
///
/// Даты сдвигаются на последние [days] дней перед сегодняшним, чтобы данные
/// было видно без прокрутки в сентябрь.
class DemoDataService {
  DemoDataService(this._db);

  final AppDatabase _db;

  Future<int> seedFoodHistory({int days = 4}) async {
    final today = todayKey();
    final menus = _menus.take(days).toList(growable: false);
    var inserted = 0;

    for (var offset = 0; offset < menus.length; offset++) {
      final day = shiftDay(today, -(offset + 1));
      // Не смешиваем тестовые дни с реальными записями пользователя.
      if (await _db.entries.countForDay(day) > 0) continue;

      for (final item in menus[offset]) {
        await _db.entries.insert(
          FoodEntry.create(
            consumedAt: dayStart(day).add(Duration(hours: item.hour)),
            mealType: item.meal,
            name: item.name,
            grams: item.grams,
            facts: item.facts,
            source: FoodSource.imported,
          ),
        );
        inserted++;
      }
    }
    return inserted;
  }

  static const List<List<_DemoItem>> _menus = [
    // 6 сентября: буррито, паста, бабл-ти, ночной буррито.
    [
      _DemoItem(
        name: 'Буррито утренние (2 шт)',
        grams: 400,
        facts: NutritionFacts(kcal: 780, proteinG: 49, fatG: 39, carbsG: 60),
        meal: MealType.breakfast,
        hour: 9,
      ),
      _DemoItem(
        name: 'Паста с трюфельным сыром',
        grams: 350,
        facts: NutritionFacts(kcal: 515, proteinG: 23, fatG: 27, carbsG: 40),
        meal: MealType.lunch,
        hour: 14,
      ),
      _DemoItem(
        name: 'Да Хун Пао тапиока',
        grams: 300,
        facts: NutritionFacts(kcal: 180, proteinG: 2, fatG: 3, carbsG: 35),
        meal: MealType.snack,
        hour: 17,
      ),
      _DemoItem(
        name: 'Буррито ночное',
        grams: 200,
        facts: NutritionFacts(kcal: 335, proteinG: 23, fatG: 15, carbsG: 27),
        meal: MealType.dinner,
        hour: 21,
      ),
    ],
    // 7 сентября: буррито, лепёшка, кальмар, квас, мини-враппер.
    [
      _DemoItem(
        name: 'Буррито (2.5 шт)',
        grams: 480,
        facts: NutritionFacts(
          kcal: 825,
          proteinG: 57.5,
          fatG: 37.5,
          carbsG: 67.5,
        ),
        meal: MealType.breakfast,
        hour: 10,
      ),
      _DemoItem(
        name: 'Лепешка тортилья',
        grams: 60,
        facts: NutritionFacts(kcal: 120, proteinG: 3, fatG: 2.5, carbsG: 21),
        meal: MealType.lunch,
        hour: 13,
      ),
      _DemoItem(
        name: 'Кальмар сушеный',
        grams: 70,
        facts: NutritionFacts(
          kcal: 196,
          proteinG: 15.4,
          fatG: 0.1,
          carbsG: 32.9,
        ),
        meal: MealType.snack,
        hour: 16,
      ),
      _DemoItem(
        name: 'Квас с сахаром',
        grams: 450,
        facts: NutritionFacts(kcal: 135, carbsG: 31.5),
        meal: MealType.snack,
        hour: 17,
      ),
      _DemoItem(
        name: 'Мини-враппер перед сном',
        grams: 120,
        facts: NutritionFacts(kcal: 200, proteinG: 14, fatG: 9, carbsG: 16),
        meal: MealType.dinner,
        hour: 22,
      ),
    ],
    // 8 сентября: блины, раф, лазанья, энергетик, кальмар, враппер.
    [
      _DemoItem(
        name: 'Блины с мясом (ВкусВилл)',
        grams: 210,
        facts: NutritionFacts(
          kcal: 469,
          proteinG: 17.4,
          fatG: 24.2,
          carbsG: 45.6,
        ),
        meal: MealType.breakfast,
        hour: 9,
      ),
      _DemoItem(
        name: 'Раф «Сливочная халва»',
        grams: 400,
        facts: NutritionFacts(
          kcal: 282,
          proteinG: 7.2,
          fatG: 14.8,
          carbsG: 29.2,
        ),
        meal: MealType.snack,
        hour: 12,
      ),
      _DemoItem(
        name: 'Лазанья с курицей (ВкусВилл)',
        grams: 260,
        facts: NutritionFacts(
          kcal: 365,
          proteinG: 29.1,
          fatG: 14.3,
          carbsG: 29.9,
        ),
        meal: MealType.lunch,
        hour: 15,
      ),
      _DemoItem(
        name: 'Энергетик Sugar-Free',
        grams: 450,
        facts: NutritionFacts(kcal: 14, carbsG: 0.6),
        meal: MealType.snack,
        hour: 17,
      ),
      _DemoItem(
        name: 'Кальмар сушеный (перекус)',
        grams: 35,
        facts: NutritionFacts(kcal: 98, proteinG: 7.7, fatG: 0.1, carbsG: 16.5),
        meal: MealType.snack,
        hour: 18,
      ),
      _DemoItem(
        name: 'Враппер поздний',
        grams: 200,
        facts: NutritionFacts(kcal: 465, proteinG: 37, fatG: 20, carbsG: 36),
        meal: MealType.dinner,
        hour: 22,
      ),
    ],
    // 9 сентября: капучино, блинчики, паста, Red Bull, враппер.
    [
      _DemoItem(
        name: 'Капучино L',
        grams: 400,
        facts: NutritionFacts(kcal: 106, proteinG: 6, fatG: 5, carbsG: 9.4),
        meal: MealType.breakfast,
        hour: 8,
      ),
      _DemoItem(
        name: 'Блинчики (210 г)',
        grams: 210,
        facts: NutritionFacts(
          kcal: 564,
          proteinG: 18.9,
          fatG: 27.3,
          carbsG: 60.7,
        ),
        meal: MealType.breakfast,
        hour: 10,
      ),
      _DemoItem(
        name: 'Паста Ризони (ВкусВилл)',
        grams: 260,
        facts: NutritionFacts(
          kcal: 417,
          proteinG: 17.2,
          fatG: 18.2,
          carbsG: 46,
        ),
        meal: MealType.lunch,
        hour: 14,
      ),
      _DemoItem(
        name: 'Red Bull Белый Персик',
        grams: 473,
        facts: NutritionFacts(kcal: 213, carbsG: 52),
        meal: MealType.snack,
        hour: 17,
      ),
      _DemoItem(
        name: 'Враппер с тунцом',
        grams: 220,
        facts: NutritionFacts(
          kcal: 415,
          proteinG: 42.5,
          fatG: 16.5,
          carbsG: 26.5,
        ),
        meal: MealType.dinner,
        hour: 22,
      ),
    ],
  ];
}

class _DemoItem {
  const _DemoItem({
    required this.name,
    required this.grams,
    required this.facts,
    required this.meal,
    required this.hour,
  });

  final String name;
  final double grams;
  final NutritionFacts facts;
  final MealType meal;
  final int hour;
}
