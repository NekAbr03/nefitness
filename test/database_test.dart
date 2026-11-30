import 'package:flutter_test/flutter_test.dart';
import 'package:ne_fitness/core/day_key.dart';
import 'package:ne_fitness/data/db/app_database.dart';
import 'package:ne_fitness/data/db/drink_kinds.dart';
import 'package:ne_fitness/data/services/backup_service.dart';
import 'package:ne_fitness/data/services/coach_context.dart';
import 'package:ne_fitness/data/services/coach_tools.dart';
import 'package:ne_fitness/data/models/enums.dart';
import 'package:ne_fitness/data/models/chat_message.dart';
import 'package:ne_fitness/data/models/coach_action.dart';
import 'package:ne_fitness/data/models/coach_memory.dart';
import 'package:ne_fitness/data/models/calendar_event.dart';
import 'package:ne_fitness/data/models/exercise_log.dart';
import 'package:ne_fitness/data/models/food_entry.dart';
import 'package:ne_fitness/data/models/food_product.dart';
import 'package:ne_fitness/data/models/health_day.dart';
import 'package:ne_fitness/data/models/measurement.dart';
import 'package:ne_fitness/data/models/nutrition_facts.dart';
import 'package:ne_fitness/data/models/user_profile.dart';
import 'package:ne_fitness/data/models/parsed_workout_plan.dart';
import 'package:ne_fitness/data/models/workout_plan_item.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase db;

  setUp(() async {
    db = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('схема создаётся, профиль и настройки сохраняются', () async {
    final created = await db.profile.ensure(UserProfile.initial);
    expect(created.id, UserProfile.singletonId);
    expect(created.sex, Sex.male);

    final updated = created.copyWith(
      heightCm: 180,
      birthYear: 1996,
      targetDeficitKcal: 450,
    );
    await db.profile.save(updated);
    final loaded = await db.profile.get();
    expect(loaded?.heightCm, 180);
    expect(loaded?.targetDeficitKcal, 450);

    final settings = await db.settings.getOrCreate();
    expect(settings.providerPreset, AiProviderPreset.openrouter);

    await db.settings.save(
      settings.copyWith(themePreference: AppThemePreference.dark),
    );
    final reloaded = await db.settings.get();
    expect(reloaded?.themePreference, AppThemePreference.dark);
    expect(reloaded?.baseUrl, settings.baseUrl);
  });

  test(
    'продукт со штрихкодом не дублируется при повторном сохранении',
    () async {
      final now = DateTime(2026, 11, 18, 10);
      final product = FoodProduct(
        barcode: '4600000000017',
        name: 'Творог',
        per100: const NutritionFacts(
          kcal: 121,
          proteinG: 17,
          fatG: 5,
          carbsG: 3,
        ),
        createdAt: now,
        updatedAt: now,
      );

      final saved = await db.products.save(product);
      expect(saved.id, isNotNull);

      final second = await db.products.save(
        product.copyWith(name: 'Творог 5%'),
      );
      expect(second.id, saved.id);

      final found = await db.products.findByBarcode('4600000000017');
      expect(found?.name, 'Творог 5%');
      expect(await db.products.count(), 1);
    },
  );

  test('поиск по библиотеке экранирует служебные символы LIKE', () async {
    final now = DateTime(2026, 11, 18);
    for (final name in ['Курица 100%', 'Курица филе', 'Рис']) {
      await db.products.save(
        FoodProduct(
          name: name,
          per100: const NutritionFacts(kcal: 100),
          createdAt: now,
          updatedAt: now,
        ),
      );
    }

    final percent = await db.products.search('100%');
    expect(percent.map((p) => p.name), contains('Курица 100%'));
    expect(percent.length, 1);

    final all = await db.products.search('Курица');
    expect(all.length, 2);
  });

  test('дневник суммирует КБЖУ по приёмам пищи', () async {
    final day = '2026-11-18';
    final at = dayStart(day).add(const Duration(hours: 9));

    final product = await db.products.save(
      FoodProduct(
        name: 'Овсянка',
        per100: const NutritionFacts(
          kcal: 370,
          proteinG: 13,
          fatG: 7,
          carbsG: 60,
          fiberG: 10,
        ),
        createdAt: at,
        updatedAt: at,
      ),
    );

    await db.entries.insertAll([
      FoodEntry.create(
        consumedAt: at,
        mealType: MealType.breakfast,
        name: 'Овсянка',
        grams: 80,
        facts: product.factsFor(80),
        productId: product.id,
      ),
      FoodEntry.create(
        consumedAt: at.add(const Duration(hours: 1)),
        mealType: MealType.breakfast,
        name: 'Кофе с молоком',
        grams: 200,
        facts: const NutritionFacts(kcal: 40, proteinG: 2, fatG: 2, carbsG: 4),
      ),
      FoodEntry.create(
        consumedAt: at.add(const Duration(hours: 4)),
        mealType: MealType.lunch,
        name: 'Курица',
        grams: 150,
        facts: const NutritionFacts(kcal: 250, proteinG: 40, fatG: 8),
      ),
    ]);

    final totals = await db.entries.totalsForDay(day);
    expect(totals.entryCount, 3);
    expect(totals.totals.kcal, closeTo(370 * 0.8 + 40 + 250, 0.01));
    expect(
      totals.forMeal(MealType.breakfast).proteinG,
      closeTo(13 * 0.8 + 2, 0.01),
    );
    expect(totals.forMeal(MealType.dinner).isEmpty, isTrue);

    final entries = await db.entries.forDay(day);
    expect(entries.length, 3);
    expect(entries.first.mealType, MealType.breakfast);

    await db.entries.update(entries.first.withGrams(160));
    final afterEdit = await db.entries.totalsForDay(day);
    expect(afterEdit.totals.kcal, greaterThan(totals.totals.kcal));

    await db.entries.delete(entries.first.id!);
    expect(await db.entries.countForDay(day), 2);
  });

  test('напитки хранятся в дневнике, вода суммируется отдельно', () async {
    final day = '2026-11-18';
    final at = dayStart(day).add(const Duration(hours: 10));

    await db.entries.insert(
      FoodEntry.create(
        consumedAt: at,
        mealType: MealType.drinks,
        name: 'Вода',
        grams: 250,
        facts: NutritionFacts.zero,
        drinkKind: DrinkKind.water,
      ),
    );
    await db.entries.insert(
      FoodEntry.create(
        consumedAt: at.add(const Duration(hours: 1)),
        mealType: MealType.drinks,
        name: 'Вода',
        grams: 500,
        facts: NutritionFacts.zero,
        drinkKind: DrinkKind.water,
      ),
    );
    await db.entries.insert(
      FoodEntry.create(
        consumedAt: at.add(const Duration(hours: 2)),
        mealType: MealType.drinks,
        name: 'Капучино',
        grams: 300,
        facts: const NutritionFacts(kcal: 120),
        drinkKind: DrinkKind.coffee,
      ),
    );

    final drinks = await db.entries.drinksForDay(day);
    expect(drinks.length, 3);
    expect(drinks.every((entry) => entry.isDrink), isTrue);
    expect(drinks.last.drinkKind, DrinkKind.coffee);
    expect(await db.entries.waterMlForDay(day), 750);

    final totals = await db.entries.totalsForDay(day);
    expect(totals.forMeal(MealType.drinks).kcal, 120);
    expect(totals.totals.kcal, 120);
  });

  test('старые напитки переносятся в категорию «Напитки»', () async {
    final day = '2026-11-18';
    final at = dayStart(day).add(const Duration(hours: 9));

    await db.entries.insert(
      FoodEntry.create(
        consumedAt: at,
        mealType: MealType.breakfast,
        name: 'Капучино',
        grams: 360,
        facts: const NutritionFacts(
          kcal: 103,
          proteinG: 6.1,
          fatG: 4.7,
          carbsG: 8.6,
        ),
      ),
    );
    await db.entries.insert(
      FoodEntry.create(
        consumedAt: at.add(const Duration(hours: 1)),
        mealType: MealType.breakfast,
        name: 'Шоколад',
        grams: 30,
        facts: const NutritionFacts(kcal: 160),
      ),
    );

    await normalizeDrinkKinds(db.raw);

    final entries = await db.entries.forDay(day);
    final cappuccino = entries.firstWhere((entry) => entry.name == 'Капучино');
    final chocolate = entries.firstWhere((entry) => entry.name == 'Шоколад');
    expect(cappuccino.mealType, MealType.drinks);
    expect(cappuccino.drinkKind, DrinkKind.coffee);
    expect(chocolate.mealType, MealType.breakfast);
    expect(chocolate.drinkKind, isNull);
  });

  test('суммы по диапазону дней сгруппированы по датам', () async {
    final from = '2026-11-17';
    final to = '2026-11-18';
    for (final day in [from, to]) {
      await db.entries.insert(
        FoodEntry.create(
          consumedAt: dayStart(day).add(const Duration(hours: 12)),
          mealType: MealType.lunch,
          name: 'Обед',
          grams: 300,
          facts: const NutritionFacts(kcal: 600, proteinG: 45),
        ),
      );
    }

    final totals = await db.entries.totalsForRange(from, to);
    expect(totals.length, 2);
    expect(totals.first.day, from);
    expect(totals.last.totals.kcal, 600);
  });

  test('замеры и дни Health Connect читаются в правильном порядке', () async {
    final day = '2026-11-18';
    await db.measurements.insert(
      Measurement.at(
        measuredAt: dayStart(day).add(const Duration(hours: 7)),
        weightKg: 82.4,
        bodyFatPct: 18.2,
        bmrKcal: 1810,
        source: MeasurementSource.smartScale,
      ),
    );
    await db.measurements.insert(
      Measurement.at(
        measuredAt: dayStart(day).add(const Duration(hours: 19)),
        weightKg: 81.9,
      ),
    );

    final latest = await db.measurements.latest();
    expect(latest?.weightKg, 81.9);
    expect(await db.measurements.recent().then((v) => v.length), 2);

    final withFat = await db.measurements.latestWithBodyFat();
    expect(withFat?.bodyFatPct, 18.2);
    expect(withFat?.leanMassKg, closeTo(82.4 * 0.818, 0.001));

    await db.health.upsertAll([
      HealthDay(
        day: '2026-11-17',
        steps: 5000,
        activeKcal: 320,
        syncedAt: DateTime(2026, 11, 18),
      ),
      HealthDay(
        day: day,
        steps: 9120,
        activeKcal: 540.5,
        sleepMinutes: 430,
        sleepStart: DateTime(2026, 11, 18, 0, 30),
        sleepEnd: DateTime(2026, 11, 18, 7, 40),
        syncedAt: DateTime(2026, 11, 18, 8),
      ),
    ]);

    final today = await db.health.forDay(day);
    expect(today?.steps, 9120);
    expect(today?.activeKcal, 540.5);
    expect(today?.sleepMinutes, 430);

    final sleep = await db.health.latestWithSleep();
    expect(sleep?.day, day);
    expect((await db.health.recent()).first.day, day);
  });

  test('тренировка: сессия на день, подходы и каскадное удаление', () async {
    final day = '2026-11-19';
    final at = dayStart(day).add(const Duration(hours: 18));
    final session = await db.workouts.startSession(
      programDay: 1,
      day: day,
      startedAt: at,
    );
    expect(session.id, isNotNull);

    final same = await db.workouts.startSession(programDay: 1, day: day);
    expect(same.id, session.id);

    await db.workouts.replaceLogs(session.id!, [
      ExerciseLog(
        sessionId: session.id!,
        exerciseKey: 'wall_handstand',
        setIndex: 1,
        holdSeconds: 40,
        completed: true,
        createdAt: at,
      ),
      ExerciseLog(
        sessionId: session.id!,
        exerciseKey: 'pushups',
        setIndex: 1,
        targetReps: 12,
        reps: 12,
        completed: true,
        createdAt: at,
      ),
    ]);

    final logs = await db.workouts.logsForSession(session.id!);
    expect(logs.length, 2);
    expect(logs.first.exerciseKey, 'pushups');

    await db.workouts.finishSession(
      session.id!,
      finishedAt: at.add(const Duration(minutes: 28)),
    );

    final finished = await db.workouts.sessionForDay(day, 1);
    expect(finished?.isFinished, isTrue);
    expect(finished?.durationSec, 28 * 60);
    expect(await db.workouts.completedCount(), 1);

    final previous = await db.workouts.previousFinished(1, '2026-11-20');
    expect(previous?.id, session.id);

    await db.raw.delete(
      'workout_sessions',
      where: 'id = ?',
      whereArgs: [session.id],
    );
    expect(await db.workouts.logsForSession(session.id!), isEmpty);
  });

  test('программа тренировок засеяна и редактируется', () async {
    final day1 = await db.workoutPlans.entriesForDay(1);
    expect(day1.length, 4);
    expect(day1.first.exercise.name, contains('Стойка на руках'));
    expect(day1.first.exercise.description, isNotEmpty);
    expect(day1.first.exercise.kind, ExerciseKind.hold);

    final day2 = await db.workoutPlans.entriesForDay(2);
    expect(day2.first.exercise.name, contains('Подтягивания'));

    await db.workoutPlans.replaceDay(1, [
      WorkoutPlanItem(
        programDay: 1,
        exerciseKey: day2.first.exercise.key,
        position: 0,
        sets: 4,
        targetReps: 6,
        restSeconds: 150,
        note: 'проверка',
      ),
    ]);

    final updated = await db.workoutPlans.entriesForDay(1);
    expect(updated.length, 1);
    expect(updated.first.item.sets, 4);
    expect(updated.first.item.note, 'проверка');
  });

  test('неделя тренировок засеяна и меняется', () async {
    final week = await db.workoutPlans.week();
    expect(week.length, 7);
    expect(week.firstWhere((day) => day.weekday == 1).programDay, 1);
    expect(week.firstWhere((day) => day.weekday == 2).programDay, 2);
    expect(week.firstWhere((day) => day.weekday == 3).isRest, isTrue);

    await db.workoutPlans.saveWeekday(3, 2);
    expect((await db.workoutPlans.forWeekday(3))?.programDay, 2);

    final names = await db.workoutPlans.programNames();
    expect(names[1], 'Верх и кор');
    expect(names[2], 'Тяга и низ');
    await db.workoutPlans.renameProgram(1, 'Push');
    expect((await db.workoutPlans.programNames())[1], 'Push');
  });

  test('отметка выполнения тренировки ставится и снимается', () async {
    const day = '2026-11-19';
    expect(await db.workouts.isCompleted(day, 1), isFalse);

    await db.workouts.setCompleted(day, 1, completed: true);
    expect(await db.workouts.isCompleted(day, 1), isTrue);

    await db.workouts.setCompleted(day, 1, completed: false);
    expect(await db.workouts.isCompleted(day, 1), isFalse);
  });

  test('тренировки Health Connect сохраняются в дневном агрегате', () async {
    final now = DateTime(2026, 11, 19, 12);
    await db.health.upsert(
      HealthDay(
        day: '2026-11-19',
        steps: 4000,
        workoutCount: 2,
        workoutMinutes: 55,
        syncedAt: now,
      ),
    );

    final loaded = await db.health.forDay('2026-11-19');
    expect(loaded?.workoutCount, 2);
    expect(loaded?.workoutMinutes, 55);
  });

  test('корректировка тренировки на сегодня сохраняется', () async {
    await db.workoutPlans.saveOverride('2026-11-19', 1, [
      ParsedExercise(
        name: 'Планка',
        instructions: 'Держите 30 секунд.',
        kind: ExerciseKind.hold,
        sets: 2,
        seconds: 30,
        restSeconds: 45,
      ),
    ]);

    final override = await db.workoutPlans.overrideFor('2026-11-19');
    expect(override?.programId, 1);
    expect(override?.items.single.name, 'Планка');

    await db.workoutPlans.clearOverride('2026-11-19');
    expect(await db.workoutPlans.overrideFor('2026-11-19'), isNull);
  });

  test('JSON-бэкап восстанавливает данные', () async {
    final now = DateTime(2026, 11, 19, 9);
    await db.products.save(
      FoodProduct(
        name: 'Творог',
        per100: const NutritionFacts(kcal: 121, proteinG: 17),
        createdAt: now,
        updatedAt: now,
      ),
    );
    await db.measurements.insert(
      Measurement.at(measuredAt: now, weightKg: 75.6),
    );
    await db.workoutPlans.saveCoachNote('2026-11-19', 'Сократить объём');
    await db.memories.save(
      key: 'sleep',
      category: 'health',
      value: 'Спит с 1:00 до 8:00, легко просыпается.',
    );
    await db.calendar.replaceAll([
      CalendarEvent(
        eventId: 'cal-1',
        calendarId: '1',
        title: 'Тренировка',
        startAt: now.add(const Duration(hours: 2)),
        endAt: now.add(const Duration(hours: 3)),
        syncedAt: now,
      ),
    ], syncedAt: now);

    final service = BackupService(db);
    final backup = await service.exportJson();

    await db.products.save(
      FoodProduct(
        name: 'Лишний продукт',
        per100: const NutritionFacts(kcal: 50),
        createdAt: now,
        updatedAt: now,
      ),
    );
    expect(await db.products.count(), 2);

    await service.importJson(backup);

    expect(await db.products.count(), 1);
    expect(await db.measurements.count(), 1);
    expect(await db.workoutPlans.coachNoteFor('2026-11-19'), 'Сократить объём');
    expect((await db.memories.byKey('sleep'))?.value, contains('1:00'));
    expect(await db.calendar.count(), 1);
  });

  test('действия чата сохраняются и помечаются применёнными', () async {
    final message = await db.chat.insert(
      ChatMessage(
        role: ChatRole.assistant,
        content: 'Записал вес',
        actions: const [
          CoachAction(type: 'set_weight', data: {'weight_kg': 75.6}),
        ],
        createdAt: DateTime(2026, 11, 19, 10),
      ),
    );

    final stored = await db.chat.recent();
    expect(stored.single.actions.single.type, 'set_weight');
    expect(stored.single.actionsApplied, isFalse);

    await db.chat.markActionsApplied(message.id!);
    final updated = await db.chat.recent();
    expect(updated.single.actionsApplied, isTrue);
  });

  test('сообщение чата хранит путь к прикреплённому фото', () async {
    await db.chat.insert(
      ChatMessage(
        role: ChatRole.user,
        content: 'Фото',
        imagePath: '/data/user/0/com.nekabr.recomp/files/chat_images/1.jpg',
        createdAt: DateTime(2026, 11, 20, 8),
      ),
    );

    final stored = await db.chat.recent();
    expect(stored.single.imagePath, contains('chat_images/1.jpg'));
  });

  test('память тренера перезаписывается по ключу и очищается', () async {
    final first = await db.memories.save(
      key: 'Колено',
      category: 'health',
      value: 'Беречь колено: без прыжков.',
      now: DateTime(2026, 11, 19, 9),
    );
    expect(first.key, 'колено');
    expect(await db.memories.count(), 1);

    final updated = await db.memories.save(
      key: 'колено',
      category: 'training',
      value: 'Колено: без прыжков и глубоких приседаний.',
      now: DateTime(2026, 11, 20, 9),
    );
    expect(updated.id, first.id);
    expect(updated.category, CoachMemoryCategory.training);
    expect(await db.memories.count(), 1);

    final digest = await db.memories.digest();
    expect(digest, contains('колено'));
    expect(digest, contains('Тренировки'));
    expect(digest, isNot(contains('Беречь колено')));

    await db.memories.deleteByKey('колено');
    expect(await db.memories.count(), 0);
    expect(await db.memories.digest(), 'Память пуста.');
  });

  test('инструмент remember_fact пишет в память', () async {
    final toolbox = CoachToolbox(db);
    final result = await toolbox.run('remember_fact', {
      'key': 'food_dislikes',
      'category': 'food',
      'value': 'Не любит творог и кефир.',
    });
    expect(result, contains('"saved":true'));

    final memory = await db.memories.byKey('food_dislikes');
    expect(memory?.value, 'Не любит творог и кефир.');
    expect(memory?.category, CoachMemoryCategory.food);

    final forgotten = await toolbox.run('forget_fact', {
      'key': 'food_dislikes',
    });
    expect(forgotten, contains('"deleted":true'));
    expect(await db.memories.count(), 0);
  });

  test(
    'календарь кэшируется, настройки и инструмент тренера работают',
    () async {
      final settings = await db.settings.getOrCreate();
      await db.settings.save(
        settings.copyWith(
          calendarEnabled: true,
          calendarId: '42',
          calendarName: 'Личный',
          trainingRemindersEnabled: true,
          trainingReminderMinutes: 30,
          useCalendarShifts: false,
          backupProvider: BackupProvider.webdav,
          backupAuto: true,
          backupKeep: 14,
        ),
      );
      final loaded = await db.settings.get();
      expect(loaded?.calendarEnabled, isTrue);
      expect(loaded?.calendarId, '42');
      expect(loaded?.trainingReminderMinutes, 30);
      expect(loaded?.useCalendarShifts, isFalse);
      expect(loaded?.backupProvider, BackupProvider.webdav);
      expect(loaded?.backupAuto, isTrue);
      expect(loaded?.backupKeep, 14);

      final now = DateTime.now();
      final start = DateTime(now.year, now.month, now.day, 15);
      await db.calendar.replaceAll([
        CalendarEvent(
          eventId: 'event-1',
          calendarId: '42',
          calendarName: 'Личный',
          title: 'Встреча с врачом',
          startAt: start,
          endAt: start.add(const Duration(hours: 1)),
          syncedAt: now,
        ),
      ], syncedAt: now);

      final events = await db.calendar.between(
        DateTime(now.year, now.month, now.day),
        DateTime(now.year, now.month, now.day).add(const Duration(days: 1)),
      );
      expect(events.length, 1);
      expect(events.single.title, 'Встреча с врачом');

      final toolbox = CoachToolbox(db);
      final result = await toolbox.run('get_calendar', {'days': 7});
      expect(result, contains('"enabled":true'));
      expect(result, contains('Встреча с врачом'));

      await db.calendar.clear();
      expect(await db.calendar.count(), 0);
    },
  );

  test('дневной контекст чата не берёт вчерашние сообщения', () async {
    await db.chat.insert(
      ChatMessage(
        role: ChatRole.user,
        content: 'Вчерашний вопрос',
        createdAt: DateTime(2026, 11, 18, 23, 50),
      ),
    );
    await db.chat.insert(
      ChatMessage(
        role: ChatRole.user,
        content: 'Сегодняшний вопрос',
        createdAt: DateTime(2026, 11, 19, 0, 10),
      ),
    );

    final today = await db.chat.since(dayStart('2026-11-19'));
    expect(today.length, 1);
    expect(today.single.content, 'Сегодняшний вопрос');

    final all = await db.chat.recent();
    expect(all.length, 2);

    await db.chat.clear();
    expect(await db.chat.count(), 0);
  });

  test('агрегированная статистика и транзакция доступны', () async {
    final now = DateTime(2026, 11, 18);
    await db.transaction((txn) async {
      await txn.insert('food_products', {
        'name': 'Импорт',
        'kcal_per_100g': 100.0,
        'source': 'imported',
        'created_at': now.millisecondsSinceEpoch,
        'updated_at': now.millisecondsSinceEpoch,
      });
    });

    final stats = await db.stats();
    expect(stats.schemaVersion, AppDatabase.schemaVersion);
    expect(stats.productCount, 1);
    expect(stats.entryCount, 0);
    expect(stats.sizeBytes, 0);
  });

  test('all-day событие не попадает на следующий день', () async {
    final day = DateTime(2026, 11, 24);
    await db.calendar.replaceAll([
      CalendarEvent(
        eventId: 'shift-24',
        calendarId: '1',
        title: 'Смена',
        startAt: day,
        endAt: day.add(const Duration(days: 1)),
        allDay: true,
        syncedAt: day,
      ),
    ], syncedAt: day);

    final current = await db.calendar.forDay('2026-11-24');
    final next = await db.calendar.forDay('2026-11-25');
    expect(current.length, 1);
    expect(next, isEmpty);
  });

  test('отметка выполнения привязана к выбранному дню', () async {
    await db.workouts.setCompleted('2026-11-20', 1, completed: true);
    expect(await db.workouts.isCompleted('2026-11-20', 1), isTrue);
    expect(await db.workouts.isCompleted('2026-11-21', 1), isFalse);

    await db.workouts.setCompleted('2026-11-20', 1, completed: false);
    expect(await db.workouts.isCompleted('2026-11-20', 1), isFalse);

    await db.workouts.setCompleted('2026-11-22', 1, completed: false);
    expect(await db.workouts.sessionForDay('2026-11-22', 1), isNull);
  });

  test(
    'контекст тренера видит прошлое питание, календарь и тренировки',
    () async {
      final today = todayKey();
      final yesterday = shiftDay(today, -1);
      final settings = await db.settings.getOrCreate();
      await db.settings.save(settings.copyWith(calendarEnabled: true));
      await db.entries.insert(
        FoodEntry.create(
          consumedAt: dayStart(yesterday).add(const Duration(hours: 13)),
          mealType: MealType.lunch,
          name: 'Тестовый обед',
          grams: 250,
          facts: const NutritionFacts(
            kcal: 500,
            proteinG: 30,
            fatG: 15,
            carbsG: 50,
          ),
        ),
      );
      await db.calendar.replaceAll([
        CalendarEvent(
          eventId: 'past-shift',
          calendarId: '1',
          title: 'Смена',
          startAt: dayStart(yesterday),
          endAt: dayStart(yesterday).add(const Duration(days: 1)),
          allDay: true,
          syncedAt: DateTime.now(),
        ),
      ], syncedAt: DateTime.now());

      final context = await CoachContextBuilder(db).build();
      expect(context, contains('Питание за предыдущие 6 дней'));
      expect(context, contains('$yesterday: 500 ккал'));
      expect(context, contains('Шаблон недели'));
      expect(context, contains('Смена'));
    },
  );

  test('сон прошлой ночью виден, даже если сегодня sleep пустой', () async {
    final today = todayKey();
    final yesterday = shiftDay(today, -1);
    final now = DateTime.now();
    await db.health.upsert(
      HealthDay(day: today, steps: 1200, activeKcal: 40, syncedAt: now),
    );
    await db.health.upsert(
      HealthDay(
        day: yesterday,
        sleepMinutes: 420,
        sleepStart: dayStart(yesterday).add(const Duration(hours: 23)),
        sleepEnd: dayStart(today).add(const Duration(hours: 6)),
        syncedAt: now,
      ),
    );

    final context = await CoachContextBuilder(db).build();
    expect(context, contains('Сон прошлой ночью'));
    expect(context, contains('7 ч 0 мин'));
  });
}
