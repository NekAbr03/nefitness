import 'package:flutter_test/flutter_test.dart';
import 'package:ne_fitness/core/ai_presets.dart';
import 'package:ne_fitness/core/day_key.dart';
import 'package:ne_fitness/core/energy.dart';
import 'package:ne_fitness/data/models/app_settings.dart';
import 'package:ne_fitness/data/models/enums.dart';
import 'package:ne_fitness/data/models/food_entry.dart';
import 'package:ne_fitness/data/models/food_product.dart';
import 'package:ne_fitness/data/models/nutrition_facts.dart';

void main() {
  group('NutritionFacts', () {
    const per100 = NutritionFacts(
      kcal: 100,
      proteinG: 10,
      fatG: 4,
      carbsG: 8,
      fiberG: 2,
    );

    test('масштабируется пропорционально порции', () {
      final half = per100.scaled(0.5);
      expect(half.kcal, 50);
      expect(half.proteinG, 5);
      expect(half.fatG, 2);
      expect(half.carbsG, 4);
      expect(half.fiberG, 1);
    });

    test('суммируется и не уходит в минус при вычитании', () {
      final total = per100 + per100;
      expect(total.kcal, 200);

      final left = per100 - total;
      expect(left.kcal, 0);
      expect(left.proteinG, 0);
    });

    test('энергия по макросам считается по 4/9/4', () {
      expect(per100.macroKcal, 10 * 4 + 4 * 9 + 8 * 4);
    });
  });

  group('dayKey', () {
    test('форматирует дату с ведущими нулями', () {
      expect(dayKey(DateTime(2026, 1, 5)), '2026-01-05');
    });

    test('сдвиг через границу месяца', () {
      expect(shiftDay('2026-01-31', 1), '2026-02-01');
      expect(shiftDay('2026-03-01', -1), '2026-02-28');
    });

    test('разница в сутках', () {
      expect(daysBetween('2026-11-01', '2026-11-15'), 14);
      expect(daysBetween('2026-11-15', '2026-11-01'), -14);
    });
  });

  group('EnergyCalculator', () {
    test('Миффлин — Сан Жеор для мужчины', () {
      final bmr = EnergyCalculator.mifflinStJeorBmr(
        sex: Sex.male,
        weightKg: 80,
        heightCm: 180,
        age: 30,
      );
      expect(bmr, closeTo(1780, 0.001));
    });

    test('Миффлин — Сан Жеор для женщины', () {
      final bmr = EnergyCalculator.mifflinStJeorBmr(
        sex: Sex.female,
        weightKg: 60,
        heightCm: 165,
        age: 25,
      );
      expect(bmr, closeTo(1345.25, 0.001));
    });

    test('Katch-McArdle по сухой массе', () {
      final bmr = EnergyCalculator.katchMcArdleBmr(
        weightKg: 80,
        bodyFatPct: 20,
      );
      expect(bmr, closeTo(370 + 21.6 * 64, 0.001));
    });

    test('приоритет источников BMR', () {
      final manual = EnergyCalculator.resolveBmr(
        sex: Sex.male,
        weightKg: 80,
        heightCm: 180,
        age: 30,
        bodyFatPct: 20,
        manualBmrKcal: 1900,
      );
      expect(manual, 1900);

      final byFat = EnergyCalculator.resolveBmr(
        sex: Sex.male,
        weightKg: 80,
        heightCm: 180,
        age: 30,
        bodyFatPct: 20,
      );
      expect(byFat, closeTo(1752.4, 0.001));

      final fallback = EnergyCalculator.resolveBmr(sex: Sex.male, weightKg: 80);
      expect(fallback, 80 * 22);
    });

    test('коридор дефицита', () {
      expect(
        EnergyCalculator.inDeficitCorridor(
          actualDeficitKcal: 430,
          targetDeficitKcal: 400,
        ),
        isTrue,
      );
      expect(
        EnergyCalculator.inDeficitCorridor(
          actualDeficitKcal: 120,
          targetDeficitKcal: 400,
        ),
        isFalse,
      );
    });
  });

  group('Продукт и запись дневника', () {
    final now = DateTime(2026, 11, 18, 12);
    final product = FoodProduct(
      name: 'Творог 5%',
      per100: const NutritionFacts(kcal: 121, proteinG: 17, fatG: 5, carbsG: 3),
      defaultGrams: 200,
      createdAt: now,
      updatedAt: now,
    );

    test('пересчёт порции по граммам', () {
      final facts = product.factsFor(150);
      expect(facts.kcal, closeTo(181.5, 0.001));
      expect(facts.proteinG, closeTo(25.5, 0.001));
    });

    test('граммовка под нужную калорийность', () {
      expect(product.gramsForKcal(121), closeTo(100, 0.001));
    });

    test('правка веса порции пересчитывает КБЖУ записи', () {
      final entry = FoodEntry.create(
        consumedAt: now,
        mealType: MealType.breakfast,
        name: product.name,
        grams: 100,
        facts: product.factsFor(100),
      );
      final doubled = entry.withGrams(200);
      expect(doubled.grams, 200);
      expect(doubled.facts.kcal, closeTo(242, 0.001));
      expect(doubled.day, '2026-11-18');
    });

    test('неизвестный код приёма пищи не роняет разбор', () {
      expect(MealType.fromCode('brunch'), MealType.snack);
      expect(MealType.fromCode(null), MealType.snack);
    });
  });

  group('Настройки провайдера', () {
    test('дефолт — OpenRouter с бесплатными моделями', () {
      final settings = AppSettings.defaults(now: DateTime(2026, 11, 18));
      expect(settings.providerPreset, AiProviderPreset.openrouter);
      expect(settings.baseUrl, AiPreset.openRouter.baseUrl);
      expect(settings.textModelId, endsWith(':free'));
      expect(
        settings.chatCompletionsUri.toString(),
        'https://openrouter.ai/api/v1/chat/completions',
      );
      expect(settings.isProviderConfigured, isTrue);
    });

    test(
      'пресет Groq подставляет свои модели, хвостовой слэш не ломает URL',
      () {
        final settings = AppSettings.defaults()
            .applyPreset(AiProviderPreset.groq)
            .copyWith(baseUrl: 'https://api.groq.com/openai/v1/');
        expect(settings.textModelId, 'openai/gpt-oss-20b');
        expect(
          settings.chatCompletionsUri.toString(),
          'https://api.groq.com/openai/v1/chat/completions',
        );
      },
    );

    test('пустой Base URL считается ненастроенным', () {
      final settings = AppSettings.defaults().applyPreset(
        AiProviderPreset.custom,
      );
      expect(settings.isProviderConfigured, isFalse);
    });
  });

  test('старый Google Drive мигрирует в SAF-папку', () {
    expect(BackupProvider.fromCode('google_drive'), BackupProvider.folder);
    expect(BackupProvider.fromCode('folder'), BackupProvider.folder);
  });

  test('напитки: тип напитка и приём пищи разбираются из кода', () {
    expect(MealType.fromCode('drinks'), MealType.drinks);
    expect(MealType.drinks.label, 'Напитки');
    expect(DrinkKind.tryFromCode('water'), DrinkKind.water);
    expect(DrinkKind.tryFromCode('coffee'), DrinkKind.coffee);
    expect(DrinkKind.tryFromCode('unknown'), isNull);
    expect(DrinkKind.fromCode(null), DrinkKind.other);
  });
}
