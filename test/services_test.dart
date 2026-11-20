import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ne_fitness/data/models/app_settings.dart';
import 'package:ne_fitness/data/models/chat_message.dart';
import 'package:ne_fitness/data/models/enums.dart';
import 'package:ne_fitness/data/models/nutrition_facts.dart';
import 'package:ne_fitness/data/models/parsed_meal.dart';
import 'package:ne_fitness/data/models/parsed_workout_plan.dart';
import 'package:ne_fitness/data/services/ai_food_parser.dart';
import 'package:ne_fitness/data/services/backup_cipher.dart';
import 'package:ne_fitness/data/services/open_food_facts_service.dart';
import 'package:ne_fitness/data/services/provider_discovery_service.dart';
import 'package:ne_fitness/data/services/webdav_client.dart';

void main() {
  group('AI-парсер', () {
    final settings = AppSettings.defaults().copyWith(
      baseUrl: 'https://example.test/v1',
      textModelId: 'test-model',
    );

    test('разбирает JSON в тройных бэктиках и строковые числа', () async {
      final client = MockClient((request) async {
        expect(
          request.url.toString(),
          'https://example.test/v1/chat/completions',
        );
        expect(request.headers['Authorization'], 'Bearer secret');

        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['model'], 'test-model');
        expect(body['response_format'], {'type': 'json_object'});

        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content':
                      '```json\n'
                      '{"items":['
                      '{"name":"Творог","grams":200,"kcal":242,"protein_g":"34,0",'
                      '"fat_g":10,"carbs_g":6},'
                      '{"name":"Банан","grams":120,"kcal":107}'
                      '],"advice":"Добавьте овощи к ужину."}\n```',
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final parser = AiFoodParser(client: client);
      final meal = await parser.parse(
        settings: settings,
        apiKey: 'secret',
        mealType: MealType.breakfast,
        text: 'творог и банан',
      );

      expect(meal.items.length, 2);
      expect(meal.items.first.name, 'Творог');
      expect(meal.items.first.grams, 200);
      expect(meal.items.first.facts.proteinG, 34);
      expect(meal.items.last.name, 'Банан');
      expect(meal.advice, 'Добавьте овощи к ужину.');
      expect(meal.totals.kcal, closeTo(349, 0.001));
    });

    test('кола и вода распознаются как напитки', () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content':
                      '{"items":['
                      '{"name":"Кола","grams":500,"kcal":210,"drink_kind":"soda"},'
                      '{"name":"Вода","grams":250,"kcal":0}'
                      '],"advice":""}',
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );

      final meal = await AiFoodParser(client: client).parse(
        settings: settings,
        apiKey: 'secret',
        mealType: MealType.lunch,
        text: 'кола и вода',
      );

      expect(meal.items[0].drinkKind, DrinkKind.soda);
      expect(meal.items[0].grams, 500);
      expect(meal.items[1].drinkKind, DrinkKind.water);
      expect(meal.items[1].facts.kcal, 0);

      final entry = meal.items[0].toEntry(
        mealType: MealType.lunch,
        consumedAt: DateTime(2026, 11, 21, 12),
      );
      expect(entry.mealType, MealType.drinks);
      expect(entry.drinkKind, DrinkKind.soda);
    });

    test('достаёт человекочитаемую ошибку провайдера', () async {
      final client = MockClient(
        (request) async => http.Response(
          jsonEncode({
            'error': {'message': 'Invalid API key'},
          }),
          401,
        ),
      );

      final parser = AiFoodParser(client: client);
      await expectLater(
        parser.parse(
          settings: settings,
          apiKey: 'bad',
          mealType: MealType.lunch,
          text: 'суп',
        ),
        throwsA(
          isA<AiParserException>().having(
            (error) => error.message,
            'message',
            contains('Invalid API key'),
          ),
        ),
      );
    });

    test('пустой список позиций — ошибка, а не пустой приём пищи', () async {
      final client = MockClient(
        (request) async => http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content': '{"items":[],"advice":"Опишите блюдо точнее"}',
                },
              },
            ],
          }),
          200,
        ),
      );

      final parser = AiFoodParser(client: client);
      await expectLater(
        parser.parse(
          settings: settings,
          apiKey: 'secret',
          mealType: MealType.lunch,
          text: 'что-то',
        ),
        throwsA(isA<AiParserException>()),
      );
    });
  });

  group('OpenFoodFacts', () {
    test('считает ккал из килоджоулей и берёт первый бренд', () async {
      final client = MockClient((request) async {
        expect(request.headers['User-Agent'], contains('Recomp'));
        return http.Response(
          jsonEncode({
            'status': 1,
            'product': {
              'product_name': 'Skyr',
              'brands': 'Brand A, Brand B',
              'serving_quantity': '250',
              'nutriments': {
                'energy_100g': 1000,
                'proteins_100g': 11,
                'fat_100g': 0.2,
                'carbohydrates_100g': 4,
                'fiber_100g': 1,
              },
            },
          }),
          200,
        );
      });

      final product = await OpenFoodFactsService(
        client: client,
      ).fetchByBarcode('1234567890');

      expect(product, isNotNull);
      expect(product!.name, 'Skyr');
      expect(product.brand, 'Brand A');
      expect(product.per100.kcal, closeTo(239.0, 0.1));
      expect(product.defaultGrams, 250);
      expect(product.source, FoodSource.barcode);
    });

    test('кола по штрихкоду распознаётся как напиток', () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'status': 1,
            'product': {
              'product_name': 'Coca-Cola',
              'brands': 'Coca-Cola',
              'serving_quantity': '330',
              'categories': 'Carbonated drinks, Colas, Sodas',
              'nutriments': {
                'energy-kcal_100g': 42,
                'carbohydrates_100g': 10.6,
              },
            },
          }),
          200,
        ),
      );

      final product = await OpenFoodFactsService(
        client: client,
      ).fetchByBarcode('5449000000996');

      expect(product?.drinkKind, DrinkKind.soda);
      expect(product?.defaultGrams, 330);
      expect(product?.per100.kcal, 42);
    });

    test('неизвестный штрихкод даёт null', () async {
      final client = MockClient(
        (request) async => http.Response(jsonEncode({'status': 0}), 200),
      );

      final product = await OpenFoodFactsService(
        client: client,
      ).fetchByBarcode('000');
      expect(product, isNull);
    });
  });

  group('ParsedFoodItem', () {
    const item = ParsedFoodItem(
      name: 'Курица',
      grams: 100,
      facts: NutritionFacts(kcal: 165, proteinG: 31, fatG: 3.6, carbsG: 0),
    );

    test('пересчёт граммовки сохраняет плотность', () {
      final scaled = item.withGrams(200);
      expect(scaled.grams, 200);
      expect(scaled.facts.kcal, 330);
      expect(item.kcalPerGram, closeTo(1.65, 0.001));
    });

    test('продукт для библиотеки считается на 100 г', () {
      final product = item.toProduct(now: DateTime(2026, 11, 19));
      expect(product.per100.kcal, closeTo(165, 0.001));
      expect(product.defaultGrams, 100);
      expect(product.name, 'Курица');
    });
  });

  group('График смен', () {
    final settings = AppSettings.defaults().copyWith(
      baseUrl: 'https://example.test/v1',
      visionModelId: 'vision-model',
    );

    test('разбирает смены и выходные, отбрасывая мусор', () async {
      final client = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['model'], 'vision-model');
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content':
                      '{"shifts":["2026-11-20","2026-11-21","не дата"],'
                      '"days_off":["2026-11-22","2026-11-20"],'
                      '"note":"две смены и выходной"}',
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final parsed = await AiFoodParser(client: client).parseScheduleScreenshot(
        settings: settings,
        apiKey: 'secret',
        imageBytes: Uint8List.fromList([1, 2, 3]),
      );

      expect(parsed.shifts, ['2026-11-20', '2026-11-21']);
      expect(parsed.daysOff, ['2026-11-22']);
      expect(parsed.note, 'две смены и выходной');
    });

    test('передаёт сотрудника и режим пустых ячеек в промпт', () async {
      late Map<String, dynamic> payload;
      final client = MockClient((request) async {
        payload = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content':
                      '{"shifts":["2026-11-01"],"days_off":[],"note":"ok"}',
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      await AiFoodParser(client: client).parseScheduleScreenshot(
        settings: settings,
        apiKey: 'secret',
        imageBytes: Uint8List.fromList([1]),
        employeeName: 'Матвей',
        emptyIsDayOff: true,
      );

      final messages = payload['messages'] as List<dynamic>;
      final system = (messages.first as Map)['content'] as String;
      expect(system, contains('Матвей'));
      expect(system, contains('верхние строки'));
      expect(system, contains('выходной (пользователь подтвердил)'));
    });

    test('пустой ответ модели — понятная ошибка', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': ''},
                'finish_reason': 'length',
              },
            ],
            'model': 'vision-model',
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      await expectLater(
        AiFoodParser(client: client).parseScheduleScreenshot(
          settings: settings,
          apiKey: 'secret',
          imageBytes: Uint8List.fromList([1]),
        ),
        throwsA(
          isA<AiParserException>().having(
            (error) => error.message,
            'message',
            contains('не JSON'),
          ),
        ),
      );
    });
  });

  group('Чат с тренером', () {
    final settings = AppSettings.defaults().copyWith(
      baseUrl: 'https://example.test/v1',
      textModelId: 'chat-model',
    );

    test('передаёт контекст и историю в system/user сообщения', () async {
      late Map<String, dynamic> sent;
      final client = MockClient((request) async {
        sent = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': 'Сделай мобильность и стойку у стены.'},
              },
            ],
            'model': 'chat-model',
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final answer = await AiFoodParser(client: client).chat(
        settings: settings,
        apiKey: 'secret',
        context: 'Сон: 5 ч. График: сегодня смена.',
        history: [
          ChatMessage(
            role: ChatRole.user,
            content: 'Что делать сегодня?',
            createdAt: DateTime(2026, 11, 19),
          ),
        ],
      );

      expect(answer.text, contains('стойку'));
      final messages = sent['messages'] as List<dynamic>;
      expect(messages.first['role'], 'system');
      expect(messages.first['content'], contains('Сон: 5 ч'));
      expect(messages.last['role'], 'user');
      expect(messages.last['content'], 'Что делать сегодня?');
    });

    test('потоковый ответ отдаёт reply по мере генерации', () async {
      String chunk(String text) =>
          'data: ${jsonEncode({
            'choices': [
              {
                'delta': {'content': text},
              },
            ],
          })}\n\n';

      final client = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['stream'], isTrue);
        return http.Response(
          '${chunk('{"reply":"Прив')}${chunk('ет!"}')}data: [DONE]\n\n',
          200,
          headers: {'content-type': 'text/event-stream; charset=utf-8'},
        );
      });

      final seen = <String>[];
      final answer = await AiFoodParser(client: client).chat(
        settings: settings,
        apiKey: 'secret',
        context: 'контекст',
        history: const [],
        onPartialReply: seen.add,
      );

      expect(answer.text, 'Привет!');
      expect(seen, isNotEmpty);
      expect(seen.last, 'Привет!');
    });

    test(
      'повторяет запрос без response_format, если провайдер его не знает',
      () async {
        var calls = 0;
        late Map<String, dynamic> lastPayload;
        final client = MockClient((request) async {
          calls++;
          lastPayload = jsonDecode(request.body) as Map<String, dynamic>;
          if (calls == 1) {
            return http.Response(
              jsonEncode({
                'error': {'message': 'response_format is not supported'},
              }),
              400,
            );
          }
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content':
                        '{"items":[{"name":"Суп","grams":300,"kcal":210}]}',
                  },
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        });

        final meal = await AiFoodParser(client: client).parse(
          settings: settings,
          apiKey: 'secret',
          mealType: MealType.lunch,
          text: 'суп',
        );

        expect(calls, 2);
        expect(lastPayload.containsKey('response_format'), isFalse);
        expect(meal.items.single.name, 'Суп');
      },
    );
  });

  group('Vision-модели', () {
    final settings = AppSettings.defaults().copyWith(
      baseUrl: 'https://openrouter.ai/api/v1',
      visionModelId: 'text/only-model',
    );

    test('отказ модели принимать фото помечается флагом', () async {
      final client = MockClient(
        (request) async => http.Response(
          jsonEncode({
            'error': {'message': 'No endpoints found that support image input'},
          }),
          404,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );

      await expectLater(
        AiFoodParser(client: client).parseScaleScreenshot(
          settings: settings,
          apiKey: 'secret',
          imageBytes: Uint8List.fromList([1, 2, 3]),
        ),
        throwsA(
          isA<AiParserException>()
              .having(
                (error) => error.visionLikelyUnsupported,
                'vision',
                isTrue,
              )
              .having(
                (error) => error.message,
                'message',
                contains('image input'),
              ),
        ),
      );
    });

    test('testVision отправляет картинку и возвращает ответ', () async {
      late Map<String, dynamic> payload;
      final client = MockClient((request) async {
        payload = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': 'видно'},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final reply = await AiFoodParser(
        client: client,
      ).testVision(settings: settings, apiKey: 'secret');

      expect(reply, 'видно');
      final messages = payload['messages'] as List<dynamic>;
      final content = (messages.single as Map)['content'] as List<dynamic>;
      expect(
        content.any((part) => (part as Map)['type'] == 'image_url'),
        isTrue,
      );
    });
  });

  group('Ограничение частоты (429)', () {
    final settings = AppSettings.defaults().copyWith(
      baseUrl: 'https://example.test/v1',
      textModelId: 'test-model',
    );

    test('повторяет запрос и возвращает ответ со второй попытки', () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        if (calls == 1) {
          return http.Response(
            jsonEncode({
              'error': {'message': 'Provider returned error'},
            }),
            429,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': 'ок'},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final reply = await AiFoodParser(
        client: client,
        retryDelays: const [Duration.zero, Duration.zero],
      ).testConnection(settings: settings, apiKey: 'secret');

      expect(calls, 2);
      expect(reply, 'ок');
    });

    test('после всех повторов объясняет лимит по-русски', () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        return http.Response(
          jsonEncode({
            'error': {'message': 'Provider returned error'},
          }),
          429,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      await expectLater(
        AiFoodParser(
          client: client,
          retryDelays: const [Duration.zero, Duration.zero],
        ).testConnection(settings: settings, apiKey: 'secret'),
        throwsA(
          isA<AiParserException>().having(
            (error) => error.message,
            'message',
            contains('ограничил частоту'),
          ),
        ),
      );
      expect(calls, 3);
    });
  });

  group('Список моделей провайдера', () {
    test('определяет провайдера по префиксу ключа и URL', () {
      final service = ProviderDiscoveryService(
        client: MockClient((_) async => http.Response('{}', 200)),
      );

      expect(
        service.detectPreset(apiKey: 'sk-or-v1-abc', baseUrl: ''),
        AiProviderPreset.openrouter,
      );
      expect(
        service.detectPreset(apiKey: 'gsk_abc', baseUrl: ''),
        AiProviderPreset.groq,
      );
      expect(
        service.detectPreset(apiKey: 'AIzaSyExample', baseUrl: ''),
        AiProviderPreset.google,
      );
      expect(
        service.detectPreset(apiKey: 'xai-example', baseUrl: ''),
        AiProviderPreset.xai,
      );
      expect(
        service.detectPreset(apiKey: '', baseUrl: 'https://api.mistral.ai/v1'),
        AiProviderPreset.mistral,
      );
      expect(
        service.detectPreset(
          apiKey: 'secret',
          baseUrl: 'https://proxy.example.com/v1',
        ),
        AiProviderPreset.custom,
      );
    });

    test('парсит /models: vision-флаг, бесплатность и цены', () async {
      final client = MockClient((request) async {
        expect(request.url.toString(), 'https://openrouter.ai/api/v1/models');
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 'google/gemma-4-31b-it:free',
                'name': 'Gemma 4 31B',
                'context_length': 262144,
                'architecture': {
                  'input_modalities': ['text', 'image'],
                },
                'pricing': {'prompt': '0', 'completion': '0'},
              },
              {
                'id': 'openai/gpt-5',
                'context_length': 128000,
                'architecture': {
                  'input_modalities': ['text'],
                },
                'pricing': {'prompt': '0.000003', 'completion': '0.000012'},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final models = await ProviderDiscoveryService(
        client: client,
      ).fetchModels(baseUrl: 'https://openrouter.ai/api/v1/', apiKey: 'k');

      expect(models.length, 2);
      expect(models.first.id, 'google/gemma-4-31b-it:free');
      expect(models.first.supportsImages, isTrue);
      expect(models.first.isFree, isTrue);
      expect(models.first.contextLabel, '262K');

      expect(models.last.supportsImages, isFalse);
      expect(models.last.isFree, isFalse);
      expect(models.last.promptPricePerMillion, closeTo(3, 0.001));
    });

    test('Groq-модель qwen помечается как понимающая фото', () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'data': [
              {'id': 'qwen/qwen3.8-27b', 'context_window': 131072},
              {'id': 'openai/gpt-oss-20b', 'context_window': 131072},
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );

      final models = await ProviderDiscoveryService(
        client: client,
      ).fetchModels(baseUrl: 'https://api.groq.com/openai/v1', apiKey: 'gsk_x');

      expect(
        models.firstWhere((model) => model.id.contains('qwen')).supportsImages,
        isTrue,
      );
      expect(
        models
            .firstWhere((model) => model.id.contains('gpt-oss'))
            .supportsImages,
        isFalse,
      );
    });
  });

  group('План тренировки от тренера', () {
    final settings = AppSettings.defaults().copyWith(
      baseUrl: 'https://example.test/v1',
      textModelId: 'coach-model',
    );

    test('разбирает упражнения с reps и hold', () async {
      final client = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final system = ((body['messages'] as List).first as Map)['content'];
        expect(system, contains('беречь колено'));

        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content':
                      '{"items":['
                      '{"name":"Стойка у стены","kind":"hold","sets":3,'
                      '"seconds":40,"rest_seconds":90,"instructions":"Дышите ровно."},'
                      '{"name":"Отжимания","kind":"reps","sets":4,"reps":12,'
                      '"rest_seconds":75,"instructions":"Локти под 45 градусов."}'
                      '],"note":"Прогрессия по секундам."}',
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final plan = await AiFoodParser(client: client).generateWorkoutPlan(
        settings: settings,
        apiKey: 'secret',
        programDay: 1,
      );

      expect(plan.items.length, 2);
      expect(plan.items.first.kind, ExerciseKind.hold);
      expect(plan.items.first.seconds, 40);
      expect(plan.items.last.kind, ExerciseKind.reps);
      expect(plan.items.last.reps, 12);
      expect(plan.note, contains('Прогрессия'));
    });
  });

  group('Расписание недели', () {
    test('разбирает дни и отдых, в том числе строковые значения', () async {
      final settings = AppSettings.defaults().copyWith(
        baseUrl: 'https://example.test/v1',
        textModelId: 'coach-model',
      );
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content':
                      '{"days":{"1":1,"2":"rest","3":2,"4":null,"5":"1",'
                      '"6":null,"7":null},"note":"две тренировки"}',
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );

      final split = await AiFoodParser(
        client: client,
      ).generateWeekSplit(settings: settings, apiKey: 'secret');

      expect(split.days[1], 1);
      expect(split.days[2], isNull);
      expect(split.days[3], 2);
      expect(split.days[5], 1);
      expect(split.trainingDays, 3);
      expect(split.note, 'две тренировки');
    });
  });

  group('Действия тренера', () {
    test('разбирает JSON-конверт с действиями', () async {
      final settings = AppSettings.defaults().copyWith(
        baseUrl: 'https://example.test/v1',
        textModelId: 'coach-model',
      );
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content':
                      '{"reply":"Записал вес и поправил неделю.",'
                      '"actions":[{"type":"set_weight","weight_kg":75.6},'
                      '{"type":"update_week","days":{"1":1,"2":null,"3":2,'
                      '"4":null,"5":1,"6":null,"7":null}}]}',
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );

      final reply = await AiFoodParser(client: client).chat(
        settings: settings,
        apiKey: 'secret',
        context: 'контекст',
        history: const [],
      );

      expect(reply.text, contains('Записал вес'));
      expect(reply.actions.length, 2);
      expect(reply.actions.first.type, 'set_weight');
      expect(reply.actions.first.data['weight_kg'], 75.6);
      expect(reply.actions.last.type, 'update_week');
    });

    test('обычный markdown без конверта не ломает чат', () async {
      final settings = AppSettings.defaults().copyWith(
        baseUrl: 'https://example.test/v1',
        textModelId: 'coach-model',
      );
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': '**Совет:** сегодня отдых.'},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );

      final reply = await AiFoodParser(client: client).chat(
        settings: settings,
        apiKey: 'secret',
        context: 'контекст',
        history: const [],
      );

      expect(reply.actions, isEmpty);
      expect(reply.text, contains('Совет'));
    });
  });

  group('Разминка в плане', () {
    test('kind warmup разбирается с секундами и одним подходом', () {
      final item = ParsedExercise.fromJson({
        'name': 'Разминка',
        'kind': 'warmup',
        'sets': 1,
        'seconds': 300,
        'rest_seconds': 30,
        'instructions': 'Суставы и запястья.',
      });

      expect(item.kind, ExerciseKind.warmup);
      expect(item.sets, 1);
      expect(item.seconds, 300);
      expect(item.reps, isNull);
      expect(item.targetLabel, contains('мин'));
    });
  });

  group('Инструменты тренера', () {
    final settings = AppSettings.defaults().copyWith(
      baseUrl: 'https://example.test/v1',
      textModelId: 'coach-model',
    );
    ChatMessage userMessage() => ChatMessage(
      role: ChatRole.user,
      content: 'Покажи мои замеры',
      createdAt: DateTime(2026, 11, 19),
    );

    test('выполняет tool_call и присылает результат обратно модели', () async {
      var calls = 0;
      var executed = '';
      final client = MockClient((request) async {
        calls++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (calls == 1) {
          expect(body['tools'], isA<List<dynamic>>());
          expect((body['tools'] as List).isNotEmpty, isTrue);
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': null,
                    'tool_calls': [
                      {
                        'id': 'call_1',
                        'type': 'function',
                        'function': {
                          'name': 'get_measurements',
                          'arguments': '{"limit":3}',
                        },
                      },
                    ],
                  },
                  'finish_reason': 'tool_calls',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }

        final messages = body['messages'] as List<dynamic>;
        expect(
          messages.any((message) => (message as Map)['role'] == 'tool'),
          isTrue,
        );
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content': '{"reply":"Вот ваши замеры.","actions":[]}',
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final reply = await AiFoodParser(client: client).coachChat(
        settings: settings,
        apiKey: 'secret',
        context: 'контекст',
        history: [userMessage()],
        executeTool: (name, arguments) async {
          executed = name;
          return '{"items":[]}';
        },
      );

      expect(executed, 'get_measurements');
      expect(calls, 2);
      expect(reply.text, contains('Вот ваши замеры'));
    });

    test('откатывается к чату без tools, если провайдер их не умеет', () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (calls == 1) {
          return http.Response(
            jsonEncode({
              'error': {'message': 'tools are not supported'},
            }),
            400,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        expect(body.containsKey('tools'), isFalse);
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': '**Ок**, вот ответ без инструментов.'},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final reply = await AiFoodParser(client: client).coachChat(
        settings: settings,
        apiKey: 'secret',
        context: 'контекст',
        history: [userMessage()],
        executeTool: (name, arguments) async => '{}',
      );

      expect(calls, 2);
      expect(reply.text, contains('без инструментов'));
    });
  });

  group('Облачный бэкап', () {
    test('шифрует и расшифровывает JSON паролем', () async {
      const cipher = BackupCipher();
      final source = {
        'app': 'neFitness',
        'formatVersion': 11,
        'tables': {
          'coach_memory': [
            {'key': 'knee', 'value': 'беречь колено'},
          ],
        },
      };

      final bytes = await cipher.encrypt(source, 'correct horse battery');
      expect(utf8.decode(bytes), contains('nefitness-encrypted'));
      expect(utf8.decode(bytes), isNot(contains('колено')));

      final restored = await cipher.decrypt(bytes, 'correct horse battery');
      expect(restored['app'], 'neFitness');
      expect(restored['tables'], isA<Map>());

      await expectLater(
        cipher.decrypt(bytes, 'wrong'),
        throwsA(isA<BackupCipherException>()),
      );
    });

    test('WebDAV читает список файлов из PROPFIND', () async {
      final client = MockClient((request) async {
        expect(request.method, 'PROPFIND');
        expect(request.headers['Authorization'], startsWith('Basic '));
        return http.Response('''<?xml version="1.0" encoding="utf-8"?>
          <d:multistatus xmlns:d="DAV:">
            <d:response>
              <d:href>/nefitness/</d:href>
              <d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop></d:propstat>
            </d:response>
            <d:response>
              <d:href>/nefitness/nefitness-backup-20261120-120000.nefbackup</d:href>
              <d:propstat><d:prop>
                <d:getcontentlength>2048</d:getcontentlength>
                <d:getlastmodified>Fri, 20 Nov 2026 12:00:00 GMT</d:getlastmodified>
                <d:resourcetype/>
              </d:prop></d:propstat>
            </d:response>
          </d:multistatus>''', 207);
      });

      final files = await WebDavClient(
        baseUrl: 'https://dav.example.test/nefitness/',
        username: 'user',
        password: 'pass',
        client: client,
      ).list();

      expect(files.length, 1);
      expect(files.single.name, contains('nefitness-backup'));
      expect(files.single.size, 2048);
      expect(files.single.modified?.year, 2026);
    });
  });
}
