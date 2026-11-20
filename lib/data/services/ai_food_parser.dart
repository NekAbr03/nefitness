import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/app_settings.dart';
import '../models/enums.dart';
import '../models/food_product.dart';
import '../models/nutrition_facts.dart';
import '../models/chat_message.dart';
import '../models/coach_action.dart';
import 'coach_tools.dart';
import '../models/parsed_meal.dart';
import '../models/parsed_schedule.dart';
import '../models/parsed_workout_plan.dart';
import '../models/scale_reading.dart';

/// Ошибка обращения к AI-провайдеру с человекочитаемым текстом.
class AiParserException implements Exception {
  AiParserException(
    this.message, {
    this.statusCode,
    this.visionLikelyUnsupported = false,
  });

  final String message;
  final int? statusCode;

  /// true, если провайдер явно отверг изображение (модель текстовая).
  final bool visionLikelyUnsupported;

  @override
  String toString() => message;
}

/// Универсальный клиент `/chat/completions` для OpenRouter, Groq и своих
/// прокси. Ключ приходит из secure storage, Base URL и модели — из настроек.
class AiFoodParser {
  AiFoodParser({http.Client? client, List<Duration>? retryDelays})
    : _client = client ?? http.Client(),
      _retryDelays =
          retryDelays ?? const [Duration(seconds: 2), Duration(seconds: 5)];

  final http.Client _client;

  /// Паузы перед повтором при 429/5xx. В тестах подменяются нулями.
  final List<Duration> _retryDelays;

  static const Duration _timeout = Duration(seconds: 70);

  /// Распознаёт еду по тексту и/или фото.
  Future<ParsedMeal> parse({
    required AppSettings settings,
    required String apiKey,
    required MealType mealType,
    String? text,
    Uint8List? imageBytes,
  }) async {
    final trimmedText = text?.trim();
    if ((trimmedText == null || trimmedText.isEmpty) && imageBytes == null) {
      throw AiParserException('Добавьте описание или фото блюда.');
    }

    final model = imageBytes != null
        ? (settings.visionModelId.trim().isEmpty
              ? settings.textModelId
              : settings.visionModelId)
        : settings.textModelId;

    if (model.trim().isEmpty) {
      throw AiParserException('В настройках не указана модель.');
    }

    final userContent = <Map<String, dynamic>>[
      if (trimmedText != null && trimmedText.isNotEmpty)
        {'type': 'text', 'text': trimmedText},
      if (imageBytes != null)
        {
          'type': 'image_url',
          'image_url': {
            'url': 'data:image/jpeg;base64,${base64Encode(imageBytes)}',
          },
        },
    ];

    final payload = <String, dynamic>{
      'model': model.trim(),
      'temperature': 0.2,
      'max_tokens': 1500,
      'response_format': {'type': 'json_object'},
      'messages': [
        {'role': 'system', 'content': _systemPrompt(mealType)},
        {'role': 'user', 'content': userContent},
      ],
    };

    final reply = await _postChat(
      settings: settings,
      apiKey: apiKey,
      payload: payload,
    );

    return _parseAnswer(reply.content);
  }

  /// Минимальный запрос для кнопки «Проверить связь» в настройках.
  Future<String> testConnection({
    required AppSettings settings,
    required String apiKey,
  }) async {
    if (settings.textModelId.trim().isEmpty) {
      throw AiParserException('Укажите Model ID для текста.');
    }

    final reply = await _postChat(
      settings: settings,
      apiKey: apiKey,
      payload: {
        'model': settings.textModelId.trim(),
        'temperature': 0,
        'max_tokens': 256,
        'messages': [
          {'role': 'user', 'content': 'Ответь одним коротким словом: работает'},
        ],
      },
    );

    final text = reply.content.trim();
    if (text.isEmpty) {
      throw AiParserException(
        'Модель ${reply.model} ответила без текста '
        '(finish_reason: ${reply.finishReason ?? 'нет'}). '
        'Это бывает у reasoning-моделей с маленьким лимитом токенов или при '
        'неверном Model ID.',
      );
    }
    return text.length > 120 ? '${text.substring(0, 120)}…' : text;
  }

  /// Разбирает скриншот весов (Xiaomi Home и похожие приложения).
  Future<ScaleReading> parseScaleScreenshot({
    required AppSettings settings,
    required String apiKey,
    required Uint8List imageBytes,
  }) async {
    final model = settings.visionModelId.trim().isEmpty
        ? settings.textModelId.trim()
        : settings.visionModelId.trim();
    if (model.isEmpty) {
      throw AiParserException('В настройках не указана модель для фото.');
    }

    final reply = await _postChat(
      settings: settings,
      apiKey: apiKey,
      payload: {
        'model': model,
        'temperature': 0,
        'max_tokens': 700,
        'response_format': {'type': 'json_object'},
        'messages': [
          {'role': 'system', 'content': _scalePrompt},
          {
            'role': 'user',
            'content': [
              {
                'type': 'text',
                'text': 'Извлеки данные о теле с этого скриншота весов.',
              },
              {
                'type': 'image_url',
                'image_url': {
                  'url': 'data:image/jpeg;base64,${base64Encode(imageBytes)}',
                },
              },
            ],
          },
        ],
      },
    );

    return _parseScaleAnswer(reply.content);
  }

  ScaleReading _parseScaleAnswer(String raw) {
    final jsonText = _extractJson(raw);
    final dynamic decoded;
    try {
      decoded = jsonDecode(jsonText);
    } catch (_) {
      throw AiParserException('Модель вернула не JSON со скриншота.');
    }
    if (decoded is! Map<String, dynamic>) {
      throw AiParserException('Неожиданная структура ответа со скриншота.');
    }

    final weight = _toDouble(decoded['weight_kg']);
    if (weight == null || weight < 20 || weight > 350) {
      throw AiParserException(
        'Не удалось найти вес на скриншоте. Снимите экран с крупным числом '
        'веса в килограммах.',
      );
    }

    return ScaleReading(
      weightKg: weight,
      bodyFatPct: _bounded(decoded['body_fat_pct'], 1, 70),
      muscleMassKg: _bounded(decoded['muscle_mass_kg'], 5, 150),
      bmrKcal: _bounded(decoded['bmr_kcal'], 600, 5000),
      visceralFat: _bounded(decoded['visceral_fat'], 1, 60),
      bodyWaterPct: _bounded(decoded['body_water_pct'], 10, 80),
      note: decoded['note'] is String
          ? (decoded['note'] as String).trim()
          : null,
    );
  }

  double? _bounded(Object? value, double min, double max) {
    final parsed = _toDouble(value);
    if (parsed == null || parsed < min || parsed > max) return null;
    return parsed;
  }

  /// Google отдаёт в /models идентификаторы вида `models/gemini-...`,
  /// а OpenAI-совместимый запрос ждёт `gemini-...`. Чистим префикс.
  String _cleanModel(String value) {
    var model = value.trim();
    if (model.startsWith('models/')) {
      model = model.substring('models/'.length);
    }
    return model;
  }

  Future<_ChatReply> _postChat({
    required AppSettings settings,
    required String apiKey,
    required Map<String, dynamic> payload,
    bool allowFormatFallback = true,
  }) async {
    if (!settings.isProviderConfigured) {
      throw AiParserException('Заполните Base URL и Model ID в настройках.');
    }
    if (apiKey.trim().isEmpty) {
      throw AiParserException('Не указан API-ключ.');
    }

    final rawModel = payload['model']?.toString();
    if (rawModel != null) {
      payload['model'] = _cleanModel(rawModel);
    }

    late http.Response response;
    late String body;

    // 429 и 5xx у бесплатных моделей часто транзиентные: до двух повторов
    // с паузой (или столько, сколько просит Retry-After).
    for (var attempt = 0; ; attempt++) {
      try {
        response = await _client
            .post(
              settings.chatCompletionsUri,
              headers: {
                'Authorization': 'Bearer ${apiKey.trim()}',
                'Content-Type': 'application/json',
                'Accept': 'application/json',
                'X-Title': 'neFitness',
              },
              body: jsonEncode(payload),
            )
            .timeout(_timeout);
      } catch (error) {
        final detail = error.toString();
        final short = detail.length > 140
            ? '${detail.substring(0, 140)}…'
            : detail;
        throw AiParserException(
          'Не удалось связаться с провайдером ($short). '
          'Проверьте интернет, VPN или Base URL.',
        );
      }

      body = utf8.decode(response.bodyBytes, allowMalformed: true);

      if (!_isRetryableStatus(response.statusCode) ||
          attempt >= _retryDelays.length) {
        break;
      }
      await Future<void>.delayed(_retryDelay(response, attempt));
    }

    // Часть моделей не поддерживает response_format: повторяем без него,
    // JSON всё равно достанем tolerant-парсером.
    if (allowFormatFallback &&
        response.statusCode == 400 &&
        payload.containsKey('response_format') &&
        body.toLowerCase().contains('response_format')) {
      final retryPayload = Map<String, dynamic>.of(payload)
        ..remove('response_format');
      return _postChat(
        settings: settings,
        apiKey: apiKey,
        payload: retryPayload,
        allowFormatFallback: false,
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final hasImage = _payloadHasImage(payload);
      throw AiParserException(
        _errorMessage(body, response.statusCode),
        statusCode: response.statusCode,
        visionLikelyUnsupported:
            hasImage && _looksLikeVisionRejection(body, response.statusCode),
      );
    }

    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      throw AiParserException('Провайдер вернул неожиданный ответ.');
    }

    return _parseChatReply(decoded, payload);
  }

  _ChatReply _parseChatReply(
    Map<String, dynamic> decoded,
    Map<String, dynamic> payload,
  ) {
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) {
      throw AiParserException('В ответе нет choices.');
    }

    final first = choices.first;
    final message = first is Map<String, dynamic> ? first['message'] : null;
    final finishReason = first is Map<String, dynamic>
        ? first['finish_reason']?.toString()
        : null;
    final servedModel = decoded['model']?.toString();

    var content = _contentToText(message);
    if (content.trim().isEmpty && message is Map<String, dynamic>) {
      // Некоторые reasoning-модели кладут текст сюда.
      content = _contentToText({
        'content': message['reasoning_content'] ?? message['reasoning'],
      });
    }
    if (content.trim().isEmpty && message is Map<String, dynamic>) {
      content = _contentToText({'content': message['refusal']});
    }

    final toolCalls = <_ToolCall>[];
    if (message is Map<String, dynamic>) {
      final rawCalls = message['tool_calls'];
      if (rawCalls is List) {
        for (final raw in rawCalls) {
          if (raw is! Map) continue;
          final function = raw['function'];
          if (function is! Map) continue;
          final name = function['name']?.toString();
          final id = raw['id']?.toString();
          if (name == null || id == null) continue;
          toolCalls.add(
            _ToolCall(
              id: id,
              name: name,
              argumentsJson: function['arguments']?.toString() ?? '{}',
            ),
          );
        }
      }
    }

    return _ChatReply(
      content: content,
      finishReason: finishReason,
      model: servedModel ?? payload['model']?.toString() ?? 'модель',
      toolCalls: toolCalls,
    );
  }

  /// Потоковый запрос: читает SSE и отдаёт куски текста по мере генерации.
  ///
  /// Если провайдер не поддерживает stream, откатывается к обычному ответу
  /// и один раз отдаёт весь текст целиком.
  Future<_ChatReply> _postChatStream({
    required AppSettings settings,
    required String apiKey,
    required Map<String, dynamic> payload,
    required void Function(String delta) onDelta,
  }) async {
    if (!settings.isProviderConfigured) {
      throw AiParserException('Заполните Base URL и Model ID в настройках.');
    }
    if (apiKey.trim().isEmpty) {
      throw AiParserException('Не указан API-ключ.');
    }

    final streamPayload = Map<String, dynamic>.of(payload)..['stream'] = true;
    final rawModel = streamPayload['model']?.toString();
    if (rawModel != null) {
      streamPayload['model'] = _cleanModel(rawModel);
    }

    http.StreamedResponse response;
    try {
      final request = http.Request('POST', settings.chatCompletionsUri)
        ..headers.addAll({
          'Authorization': 'Bearer ${apiKey.trim()}',
          'Content-Type': 'application/json',
          'Accept': 'text/event-stream',
          'X-Title': 'neFitness',
        })
        ..body = jsonEncode(streamPayload);
      response = await _client.send(request).timeout(_timeout);
    } catch (_) {
      return _streamFallback(settings, apiKey, payload, onDelta);
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final body = await response.stream.bytesToString();
      final lower = body.toLowerCase();
      final mentionsTools =
          lower.contains('tool') || lower.contains('function');
      if ((response.statusCode == 400 ||
              response.statusCode == 404 ||
              response.statusCode == 422) &&
          !mentionsTools) {
        return _streamFallback(settings, apiKey, payload, onDelta);
      }
      throw AiParserException(
        _errorMessage(body, response.statusCode),
        statusCode: response.statusCode,
        visionLikelyUnsupported:
            _payloadHasImage(streamPayload) &&
            _looksLikeVisionRejection(body, response.statusCode),
      );
    }

    // Прокси или провайдер мог ответить обычным JSON вместо SSE.
    final contentType = response.headers['content-type']?.toLowerCase() ?? '';
    if (!contentType.contains('text/event-stream')) {
      final body = await response.stream.bytesToString();
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        throw AiParserException('Провайдер вернул неожиданный ответ.');
      }
      final reply = _parseChatReply(decoded, payload);
      if (reply.content.isNotEmpty) onDelta(reply.content);
      return reply;
    }

    final content = StringBuffer();
    final reasoning = StringBuffer();
    final calls = <int, _StreamingCall>{};
    String? finishReason;
    String? servedModel;

    try {
      await for (final line
          in response.stream
              .transform(utf8.decoder)
              .transform(const LineSplitter())) {
        final trimmed = line.trim();
        if (trimmed.isEmpty || trimmed.startsWith(':')) continue;
        if (!trimmed.startsWith('data:')) continue;
        final data = trimmed.substring(5).trim();
        if (data.isEmpty) continue;
        if (data == '[DONE]') break;

        final decoded = jsonDecode(data);
        if (decoded is! Map) continue;
        if (decoded['error'] != null) {
          throw AiParserException(_errorMessage(data, 200));
        }

        servedModel ??= decoded['model']?.toString();
        final choices = decoded['choices'];
        if (choices is! List || choices.isEmpty) continue;
        final choice = choices.first;
        if (choice is! Map) continue;

        finishReason = choice['finish_reason']?.toString() ?? finishReason;
        final delta = choice['delta'];
        if (delta is! Map) continue;

        final text = _contentToText({'content': delta['content']});
        if (text.isNotEmpty) {
          content.write(text);
          onDelta(text);
        }
        final reasoningText = _contentToText({
          'content': delta['reasoning_content'] ?? delta['reasoning'],
        });
        if (reasoningText.isNotEmpty) reasoning.write(reasoningText);

        final rawCalls = delta['tool_calls'];
        if (rawCalls is List) {
          for (final raw in rawCalls) {
            if (raw is! Map) continue;
            final index = (raw['index'] as num?)?.toInt() ?? calls.length;
            final call = calls.putIfAbsent(index, _StreamingCall.new);
            final id = raw['id']?.toString();
            if (id != null && id.isNotEmpty) call.id = id;
            final function = raw['function'];
            if (function is Map) {
              final name = function['name']?.toString();
              if (name != null) call.name.write(name);
              final arguments = function['arguments']?.toString();
              if (arguments != null) call.arguments.write(arguments);
            }
          }
        }
      }
    } on FormatException {
      // Битая SSE-строка: оставляем всё, что успели накопить.
    }

    final text = content.toString().trim().isEmpty
        ? reasoning.toString().trim()
        : content.toString().trim();
    final sortedCalls = calls.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final toolCalls = <_ToolCall>[];
    for (final entry in sortedCalls) {
      final call = entry.value;
      final name = call.name.toString();
      if (name.isEmpty) continue;
      final arguments = call.arguments.toString();
      toolCalls.add(
        _ToolCall(
          id: call.id ?? 'call_${entry.key}',
          name: name,
          argumentsJson: arguments.isEmpty ? '{}' : arguments,
        ),
      );
    }

    return _ChatReply(
      content: text,
      model: servedModel ?? streamPayload['model']?.toString() ?? 'модель',
      finishReason: finishReason,
      toolCalls: toolCalls,
    );
  }

  Future<_ChatReply> _streamFallback(
    AppSettings settings,
    String apiKey,
    Map<String, dynamic> payload,
    void Function(String delta) onDelta,
  ) async {
    final reply = await _postChat(
      settings: settings,
      apiKey: apiKey,
      payload: Map<String, dynamic>.of(payload),
    );
    if (reply.content.isNotEmpty) onDelta(reply.content);
    return reply;
  }

  /// Достаёт текст поля `reply` из ещё недописанного JSON.
  ///
  /// Модель отвечает JSON-объектом; показывать пользователю сырые `{"reply":`
  /// нельзя. Если ответ пришёл обычным markdown, возвращаем его как есть.
  String? _partialCoachReply(String raw) {
    final trimmed = raw.trimLeft();
    if (trimmed.isEmpty) return null;
    if (!trimmed.startsWith('{') && !trimmed.startsWith('```')) {
      return raw;
    }

    final key = raw.indexOf('"reply"');
    if (key < 0) return null;
    final colon = raw.indexOf(':', key + 7);
    if (colon < 0) return null;

    var index = colon + 1;
    while (index < raw.length && raw[index].trim().isEmpty) {
      index++;
    }
    if (index >= raw.length || raw[index] != '"') return null;
    index++;

    final buffer = StringBuffer();
    while (index < raw.length) {
      final char = raw[index];
      if (char == '"') return buffer.toString();
      if (char != '\\') {
        buffer.write(char);
        index++;
        continue;
      }
      if (index + 1 >= raw.length) return buffer.toString();
      final escape = raw[index + 1];
      switch (escape) {
        case '"':
          buffer.write('"');
          index += 2;
        case '\\':
          buffer.write('\\');
          index += 2;
        case '/':
          buffer.write('/');
          index += 2;
        case 'b':
          buffer.write('\b');
          index += 2;
        case 'f':
          buffer.write('\f');
          index += 2;
        case 'n':
          buffer.write('\n');
          index += 2;
        case 'r':
          buffer.write('\r');
          index += 2;
        case 't':
          buffer.write('\t');
          index += 2;
        case 'u':
          if (index + 5 >= raw.length) return buffer.toString();
          final code = int.tryParse(
            raw.substring(index + 2, index + 6),
            radix: 16,
          );
          if (code == null) return buffer.toString();
          buffer.writeCharCode(code);
          index += 6;
        default:
          buffer.write(escape);
          index += 2;
      }
    }
    return buffer.toString();
  }

  String _contentToText(Object? message) {
    if (message is! Map) return '';
    final content = message['content'];
    if (content is String) return content;
    if (content is List) {
      final buffer = StringBuffer();
      for (final part in content) {
        if (part is Map && part['text'] is String) {
          buffer.write(part['text']);
        }
      }
      return buffer.toString();
    }
    return '';
  }

  /// Извлекает даты смен и выходных со скриншота графика.
  Future<ParsedSchedule> parseScheduleScreenshot({
    required AppSettings settings,
    required String apiKey,
    required Uint8List imageBytes,
    String? employeeName,
    bool emptyIsDayOff = false,
  }) async {
    final model = settings.visionModelId.trim().isEmpty
        ? settings.textModelId.trim()
        : settings.visionModelId.trim();
    if (model.isEmpty) {
      throw AiParserException('В настройках не указана модель для фото.');
    }

    final reply = await _postChat(
      settings: settings,
      apiKey: apiKey,
      payload: {
        'model': model,
        'temperature': 0,
        'max_tokens': 1200,
        'response_format': {'type': 'json_object'},
        'messages': [
          {
            'role': 'system',
            'content': _schedulePrompt(
              DateTime.now(),
              employeeName,
              emptyIsDayOff,
            ),
          },
          {
            'role': 'user',
            'content': [
              {
                'type': 'text',
                'text': 'Извлеки рабочие смены и выходные с этого скриншота.',
              },
              {
                'type': 'image_url',
                'image_url': {
                  'url': 'data:image/jpeg;base64,${base64Encode(imageBytes)}',
                },
              },
            ],
          },
        ],
      },
    );

    return _parseScheduleAnswer(reply.content);
  }

  /// Составляет домашнюю программу под ограничения пользователя.
  Future<ParsedWorkoutPlan> generateWorkoutPlan({
    required AppSettings settings,
    required String apiKey,
    required int programDay,
    String? constraints,
  }) async {
    if (settings.textModelId.trim().isEmpty) {
      throw AiParserException('Укажите Model ID для текста в настройках.');
    }

    final reply = await _postChat(
      settings: settings,
      apiKey: apiKey,
      payload: {
        'model': settings.textModelId.trim(),
        'temperature': 0.4,
        'max_tokens': 1400,
        'response_format': {'type': 'json_object'},
        'messages': [
          {
            'role': 'system',
            'content': _workoutPrompt(programDay, constraints?.trim()),
          },
          {'role': 'user', 'content': 'Составь программу на день $programDay.'},
        ],
      },
    );

    return _parseWorkoutAnswer(reply.content);
  }

  ParsedWorkoutPlan _parseWorkoutAnswer(String raw) {
    final jsonText = _extractJson(raw);
    final dynamic decoded;
    try {
      decoded = jsonDecode(jsonText);
    } catch (_) {
      throw AiParserException('Тренер вернул не JSON с планом.');
    }
    if (decoded is! Map<String, dynamic>) {
      throw AiParserException('Неожиданная структура плана тренировки.');
    }

    final rawItems = decoded['items'];
    final items = <ParsedExercise>[];
    if (rawItems is List) {
      for (final raw in rawItems) {
        if (raw is! Map) continue;
        final name = (raw['name'] as String?)?.trim();
        if (name == null || name.isEmpty) continue;

        final kind = (raw['kind'] as String?)?.toLowerCase() == 'hold'
            ? ExerciseKind.hold
            : ExerciseKind.reps;
        final sets = (_toDouble(raw['sets']) ?? 3).round().clamp(1, 10);
        final reps = (_toDouble(raw['reps']) ?? 10).round().clamp(1, 100);
        final seconds = (_toDouble(raw['seconds']) ?? 30).round().clamp(5, 300);
        final rest = (_toDouble(raw['rest_seconds']) ?? 90).round().clamp(
          15,
          300,
        );

        items.add(
          ParsedExercise(
            name: name,
            instructions:
                (raw['instructions'] as String?)?.trim() ??
                'Выполняйте в спокойном темпе, следите за техникой.',
            kind: kind,
            sets: sets,
            reps: kind == ExerciseKind.reps ? reps : null,
            seconds: kind == ExerciseKind.hold ? seconds : null,
            restSeconds: rest,
          ),
        );
        if (items.length >= 8) break;
      }
    }

    if (items.isEmpty) {
      throw AiParserException(
        'Тренер не предложил упражнений. Уточните запрос.',
      );
    }

    return ParsedWorkoutPlan(
      items: items,
      note: decoded['note'] is String
          ? (decoded['note'] as String).trim()
          : null,
    );
  }

  /// Распределяет две готовые программы по дням недели с учётом восстановления.
  Future<ParsedWeekSplit> generateWeekSplit({
    required AppSettings settings,
    required String apiKey,
    String? constraints,
  }) async {
    if (settings.textModelId.trim().isEmpty) {
      throw AiParserException('Укажите Model ID для текста в настройках.');
    }

    final reply = await _postChat(
      settings: settings,
      apiKey: apiKey,
      payload: {
        'model': settings.textModelId.trim(),
        'temperature': 0.3,
        'max_tokens': 900,
        'response_format': {'type': 'json_object'},
        'messages': [
          {'role': 'system', 'content': _weekSplitPrompt(constraints?.trim())},
          {'role': 'user', 'content': 'Распредели тренировки на неделю.'},
        ],
      },
    );

    return _parseWeekSplit(reply.content);
  }

  ParsedWeekSplit _parseWeekSplit(String raw) {
    final jsonText = _extractJson(raw);
    final dynamic decoded;
    try {
      decoded = jsonDecode(jsonText);
    } catch (_) {
      throw AiParserException('Тренер вернул не JSON с расписанием.');
    }
    if (decoded is! Map<String, dynamic>) {
      throw AiParserException('Неожиданная структура расписания.');
    }

    final rawDays = decoded['days'];
    if (rawDays is! Map) {
      throw AiParserException('В ответе нет поля days.');
    }

    final days = <int, int?>{};
    for (var weekday = 1; weekday <= 7; weekday++) {
      final value = rawDays['$weekday'] ?? rawDays[weekday];
      final parsed = _toInt(value);
      days[weekday] = (parsed == 1 || parsed == 2) ? parsed : null;
    }

    if (days.values.whereType<int>().isEmpty) {
      throw AiParserException('Тренер не назначил ни одной тренировки.');
    }

    return ParsedWeekSplit(
      days: days,
      note: decoded['note'] is String
          ? (decoded['note'] as String).trim()
          : null,
    );
  }

  String _weekSplitPrompt(String? constraints) =>
      '''
Ты — тренер. У пользователя есть две готовые программы:
A (день 1): стойка на руках у стены, отжимания, ягодичный мостик, планка.
B (день 2): подтягивания, отжимания, ягодичный мостик, планка.

Распредели их по дням недели с учётом восстановления и бережного отношения к
колену (без прыжков). Дополнительные условия: ${constraints == null || constraints.isEmpty ? 'нет' : constraints}.

Правила:
1. 3–4 тренировки в неделю, между тяжёлыми днями — отдых.
2. Не ставь A и B в соседние дни, если это перегружает плечи.
3. Дни без тренировок — null.
4. Верни РОВНО JSON:
{"days":{"1":1,"2":null,"3":2,"4":null,"5":1,"6":null,"7":null},
 "note":"короткое пояснение"}
где 1 — понедельник, 7 — воскресенье, значение — номер программы A/B или null.

  ''';

  String _workoutPrompt(int programDay, String? constraints) =>
      '''
Ты — тренер по домашним силовым тренировкам. Составь программу на день
$programDay из 4–6 упражнений.

Ограничения пользователя: ${constraints == null || constraints.isEmpty ? 'дома, без специального оборудования кроме турника и стены; беречь колено — без прыжков и глубоких приседаний' : constraints}.

Верни РОВНО один JSON-объект без markdown:
{
  "items": [
    {
      "name": "Стойка на руках у стены",
      "kind": "hold",
      "sets": 3,
      "seconds": 40,
      "rest_seconds": 90,
      "instructions": "2–3 предложения техники и дыхания"
    },
    {
      "name": "Отжимания",
      "kind": "reps",
      "sets": 3,
      "reps": 12,
      "rest_seconds": 90,
      "instructions": "2–3 предложения техники"
    }
  ],
  "note": "одно короткое замечание по прогрессии"
}

Правила:
1. kind: "reps" для повторов, "hold" для удержаний (планка, стойка),
   "warmup" для разминки.
2. Первым упражнением всегда добавляй разминку: kind "warmup", sets 1,
   seconds 300, rest_seconds 30, короткая инструкция (суставы, запястья, плечи).
3. Для reps заполняй reps, для hold — seconds; лишнее поле не добавляй.
4. sets 2–5, rest_seconds 30–180.
5. Инструкции — на русском, кратко и по делу, с бережным отношением к колену.
6. Без оборудования, кроме пола, стены и турника.
''';

  ParsedSchedule _parseScheduleAnswer(String raw) {
    final jsonText = _extractJson(raw);
    final dynamic decoded;
    try {
      decoded = jsonDecode(jsonText);
    } catch (_) {
      throw AiParserException('Модель вернула не JSON с графиком.');
    }
    if (decoded is! Map<String, dynamic>) {
      throw AiParserException('Неожиданная структура ответа с графиком.');
    }

    final shifts = _dates(decoded['shifts']);
    final daysOff = _dates(
      decoded['days_off'],
    ).where((date) => !shifts.contains(date)).toList(growable: false);

    if (shifts.isEmpty && daysOff.isEmpty) {
      throw AiParserException(
        'На скриншоте не нашлось дат. Снимите экран с календарём графика '
        'целиком и повторите.',
      );
    }

    return ParsedSchedule(
      shifts: shifts,
      daysOff: daysOff,
      note: decoded['note'] is String
          ? (decoded['note'] as String).trim()
          : null,
    );
  }

  List<String> _dates(Object? value) {
    if (value is! List) return const [];
    final result = <String>[];
    for (final item in value) {
      if (item is! String) continue;
      final trimmed = item.trim();
      final parsed = DateTime.tryParse(trimmed);
      if (parsed == null) continue;
      final normalized =
          '${parsed.year.toString().padLeft(4, '0')}-'
          '${parsed.month.toString().padLeft(2, '0')}-'
          '${parsed.day.toString().padLeft(2, '0')}';
      if (!result.contains(normalized)) result.add(normalized);
      if (result.length >= 120) break;
    }
    return result;
  }

  /// Чат с tool-calling: модель может запрашивать данные инструментами.
  ///
  /// Если провайдер не поддерживает tools, автоматически откатываемся к
  /// обычному чату с расширенным контекстом.
  Future<CoachReply> coachChat({
    required AppSettings settings,
    required String apiKey,
    required String context,
    required List<ChatMessage> history,
    required Future<String> Function(
      String name,
      Map<String, dynamic> arguments,
    )
    executeTool,
    Uint8List? imageBytes,
    void Function(String text)? onPartialReply,
  }) async {
    if (settings.textModelId.trim().isEmpty) {
      throw AiParserException('Укажите Model ID для текста в настройках.');
    }
    if (imageBytes != null && settings.visionModelId.trim().isEmpty) {
      throw AiParserException(
        'Для фото выберите мультимодальную модель в настройках.',
      );
    }

    final model = imageBytes == null
        ? settings.textModelId.trim()
        : (settings.visionModelId.trim().isEmpty
              ? settings.textModelId.trim()
              : settings.visionModelId.trim());

    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': _chatSystemPrompt(context)},
    ];
    for (var index = 0; index < history.length; index++) {
      final message = history[index];
      final isLast = index == history.length - 1;
      if (imageBytes != null && isLast && message.isUser) {
        messages.add({
          'role': message.role.code,
          'content': [
            {'type': 'text', 'text': message.content},
            {
              'type': 'image_url',
              'image_url': {
                'url': 'data:image/jpeg;base64,${base64Encode(imageBytes)}',
              },
            },
          ],
        });
      } else {
        messages.add({'role': message.role.code, 'content': message.content});
      }
    }

    for (var round = 0; round < 3; round++) {
      final _ChatReply reply;
      final rawBuffer = StringBuffer();
      try {
        reply = await _postChatStream(
          settings: settings,
          apiKey: apiKey,
          payload: {
            'model': model,
            'temperature': 0.5,
            'max_tokens': 1600,
            'tools': coachToolDefinitions,
            'tool_choice': 'auto',
            'messages': messages,
          },
          onDelta: (delta) {
            rawBuffer.write(delta);
            final preview = _partialCoachReply(rawBuffer.toString());
            if (preview != null) onPartialReply?.call(preview);
          },
        );
      } on AiParserException catch (error) {
        final status = error.statusCode;
        final mentionsTools =
            error.message.toLowerCase().contains('tool') ||
            error.message.toLowerCase().contains('function');
        if (status != null &&
            (status == 400 || status == 404 || status == 422) &&
            mentionsTools) {
          return chat(
            settings: settings,
            apiKey: apiKey,
            context: context,
            history: history,
            imageBytes: imageBytes,
            onPartialReply: onPartialReply,
          );
        }
        rethrow;
      }

      if (reply.toolCalls.isEmpty) {
        final text = reply.content.trim();
        if (text.isEmpty) {
          throw AiParserException(
            'Модель ${reply.model} вернула пустой ответ '
            '(finish_reason: ${reply.finishReason ?? 'нет'}).',
          );
        }
        return _parseCoachReply(text);
      }

      messages.add({
        'role': 'assistant',
        'content': reply.content.isEmpty ? null : reply.content,
        'tool_calls': [
          for (final call in reply.toolCalls)
            {
              'id': call.id,
              'type': 'function',
              'function': {'name': call.name, 'arguments': call.argumentsJson},
            },
        ],
      });

      for (final call in reply.toolCalls) {
        final result = await executeTool(call.name, call.arguments);
        messages.add({
          'role': 'tool',
          'tool_call_id': call.id,
          'content': result,
        });
      }
    }

    throw AiParserException('Тренер слишком долго запрашивал данные.');
  }

  /// Диалог с тренером: контекст уже собран приложением.
  Future<CoachReply> chat({
    required AppSettings settings,
    required String apiKey,
    required String context,
    required List<ChatMessage> history,
    Uint8List? imageBytes,
    void Function(String text)? onPartialReply,
  }) async {
    if (settings.textModelId.trim().isEmpty) {
      throw AiParserException('Укажите Model ID для текста в настройках.');
    }
    if (imageBytes != null && settings.visionModelId.trim().isEmpty) {
      throw AiParserException(
        'Для фото выберите мультимодальную модель в настройках.',
      );
    }

    final model = imageBytes == null
        ? settings.textModelId.trim()
        : (settings.visionModelId.trim().isEmpty
              ? settings.textModelId.trim()
              : settings.visionModelId.trim());

    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': _chatSystemPrompt(context)},
    ];
    for (var index = 0; index < history.length; index++) {
      final message = history[index];
      final isLast = index == history.length - 1;
      if (imageBytes != null && isLast && message.isUser) {
        messages.add({
          'role': message.role.code,
          'content': [
            {'type': 'text', 'text': message.content},
            {
              'type': 'image_url',
              'image_url': {
                'url': 'data:image/jpeg;base64,${base64Encode(imageBytes)}',
              },
            },
          ],
        });
      } else {
        messages.add({'role': message.role.code, 'content': message.content});
      }
    }

    final rawBuffer = StringBuffer();
    final reply = await _postChatStream(
      settings: settings,
      apiKey: apiKey,
      payload: {
        'model': model,
        'temperature': 0.5,
        'max_tokens': 1400,
        'messages': messages,
      },
      onDelta: (delta) {
        rawBuffer.write(delta);
        final preview = _partialCoachReply(rawBuffer.toString());
        if (preview != null) onPartialReply?.call(preview);
      },
    );

    final text = reply.content.trim();
    if (text.isEmpty) {
      throw AiParserException(
        'Модель ${reply.model} вернула пустой ответ '
        '(finish_reason: ${reply.finishReason ?? 'нет'}). '
        'Попробуйте другую модель в настройках.',
      );
    }
    return _parseCoachReply(text);
  }

  CoachReply _parseCoachReply(String raw) {
    final jsonText = _extractJson(raw);
    try {
      final decoded = jsonDecode(jsonText);
      if (decoded is Map<String, dynamic> && decoded['reply'] is String) {
        return CoachReply(
          text: (decoded['reply'] as String).trim(),
          actions: CoachAction.listFromJson(decoded['actions']),
        );
      }
    } catch (_) {
      // Модель ответила обычным markdown — так тоже можно.
    }
    return CoachReply(text: raw.trim());
  }

  String _chatSystemPrompt(String context) =>
      '''
Ты — персональный тренер и нутрициолог приложения neFitness.
Отвечай ТОЛЬКО валидным JSON без markdown вокруг:
{
  "reply": "ответ пользователю в markdown (списки, **жирный**)",
  "actions": []
}

Действия добавляй, только если пользователь прямо просит что-то изменить.
Форматы:
1. Записать вес:
{"type":"set_weight","weight_kg":75.6,"body_fat_pct":18.9}
2. Расписание недели (1 — Пн … 7 — Вс, значение — программа 1/2 или null):
{"type":"update_week","days":{"1":1,"2":null,"3":2,"4":null,"5":1,"6":null,"7":null},"note":"почему так"}
3. Заменить программу на будущее:
{"type":"update_program","program":1,"items":[{"name":"Отжимания","kind":"reps","sets":3,"reps":12,"rest_seconds":90,"instructions":"техника"}]}
4. Скорректировать только сегодняшнюю тренировку (не меняя будущие):
{"type":"update_today","date":"2026-11-19","program":1,"items":[...]}
5. Заметка/рекомендация к тренировке (видна на экране тренировок):
{"type":"set_workout_note","date":"2026-11-19","text":"сегодня сократить объём"}
6. Цели, профиль и рабочее окно (любые поля можно опускать):
{"type":"update_profile","target_deficit_kcal":450,"protein_g_per_kg":1.9,
 "activity_factor":1.45,"height_cm":180,"birth_year":1996,
 "work_start_hour":10,"work_end_hour":22,"work_pattern":"five_two"}
7. Добавить событие или напоминание в календарь:
{"type":"add_calendar_event","date":"2026-11-21","start_time":"19:00",
 "duration_minutes":45,"title":"Тренировка: Верх и кор",
 "description":"Разминка 10 минут","reminder_minutes":60}
8. Запасной способ запомнить факт, если инструменты недоступны:
{"type":"save_memory","key":"knee","category":"health",
 "value":"Беречь колено: без прыжков и глубоких приседаний."}

КОНТЕКСТ И ФОТО:
- В контексте ниже есть дневник еды и напитков за сегодня, вода, замеры,
  сон, тренировки, календарь и память. Используй эти данные и не спрашивай
  то, что уже известно.
- Если к сообщению приложено фото, оно передано тебе как изображение.
  Не утверждай, что не видишь фото или у тебя нет доступа к камере.
  Опиши, что на нём, и используй это в ответе.

ПАМЯТЬ:
- В контексте ниже есть долговременная память. История прошлых дней не
  передаётся, поэтому важные факты должны жить в памяти, а не в чате.
- Когда пользователь сообщает устойчивый факт о себе (травмы, ограничения,
  вкусы и непереносимость, режим сна, работа и смены, инвентарь, привычки,
  цели, важные события) — сразу сохраняй его через remember_fact. Не спрашивай
  разрешения на сохранение.
- Если факт изменился, используй тот же key с новым value — произойдёт
  перезапись. Не создавай второй факт про то же самое.
- Один факт — 1–3 предложения. Не сохраняй разовые эмоции, догадки, диагнозы
  без слов пользователя, пароли, ключи и платёжные данные.
- Если факт устарел или пользователь просит забыть — forget_fact.
- Если инструменты недоступны, верни действие save_memory с тем же key.

Правила:
- Учитывай рабочее окно и формат работы из контекста: тренировки ставь вне
  рабочих часов; при сменах не планируй силовые после ночной смены.
- Учитывай события календаря: не ставь тренировку на занятое время. Если
  событий нет, не выдумывай их. Календарь — это факты, а не догадки.
- Если пользователь просит напомнить о тренировке или добавить её в
  календарь, используй add_calendar_event с reminder_minutes. Без явной
  просьбы события не создавай.
- Если календарь не подключён, предложи включить его в Настройках →
  Календарь, но не блокируй ответ.
- Не ограничивайся выходными: если график 5/2, можно ставить короткие
  тренировки в будни вечером, если это разумно.
- Учитывай сон и бережное отношение к колену (без прыжков и глубоких приседаний).
- Цели и профиль меняй только по просьбе; объясни, почему предлагаешь
  новые значения. work_pattern: "shift", "five_two" или "free".
- Можешь запрашивать данные инструментами (замеры, питание, сон, тренировки,
  график смен, продукты, память) — используй их, если в контексте не хватает
  деталей.
- Память — не повод переспрашивать: если факт уже есть, опирайся на него.
- Если пользователь просто спрашивает — "actions": [].
- В reply кратко объясни, что предлагаешь и почему.

КОНТЕКСТ ПОЛЬЗОВАТЕЛЯ:
$context
''';

  String _schedulePrompt(
    DateTime today,
    String? employeeName,
    bool emptyIsDayOff,
  ) {
    final iso =
        '${today.year}-'
        '${today.month.toString().padLeft(2, '0')}-'
        '${today.day.toString().padLeft(2, '0')}';
    final employee = (employeeName == null || employeeName.trim().isEmpty)
        ? 'не указан'
        : employeeName.trim();

    return '''
Ты разбираешь скриншот таблицы рабочего графика (Excel/Google Sheets или
мессенджер). Сегодня: $iso. Нужный сотрудник: $employee.

Как устроена такая таблица:
- столбцы — дни месяца: 1.11, 2.11, … 30.11; над числами может быть строка
  с днями недели;
- строки сгруппированы по сотрудникам; у каждого несколько строк:
  «С» (смена), «ДО» (день отдыха), «Смена»;
- верхние строки «С / ДО / Смена» без имени — суммарные счётчики по всей
  команде. Их НЕЛЬЗЯ приписывать сотруднику;
- числа в ячейках (11, 7, 18) — часы смены;
- «в» / «В» — выходной, «от» / «ОТ» — отпуск;
- пустая ячейка — ${emptyIsDayOff ? 'выходной (пользователь подтвердил)' : 'нет данных (не добавляй день)'}.

Правила:
1. Разбирай ТОЛЬКО блок строк нужного сотрудника (ищи его имя в левой колонке).
2. Число в ячейке → дата в shifts. «в»/«от» → дата в days_off.
3. ${emptyIsDayOff ? 'Пустые ячейки строки сотрудника добавляй в days_off.' : 'Пустые ячейки игнорируй.'}
   Верхние счётчики игнорируй всегда.
4. Год бери из заголовка таблицы; если не указан — $iso.
5. Если сотрудник «не указан», а в таблице несколько людей — верни пустые
   массивы и note «Укажите сотрудника из таблицы».
6. Если сотрудник не найден — пустые массивы и note с этим.
7. Не выдумывай даты, которых нет в строке сотрудника.

Верни РОВНО один JSON-объект без markdown:
{"shifts": ["2026-11-01"], "days_off": ["2026-11-04"], "note": "кратко"}
''';
  }

  bool _isRetryableStatus(int statusCode) =>
      statusCode == 429 ||
      statusCode == 500 ||
      statusCode == 502 ||
      statusCode == 503 ||
      statusCode == 504;

  Duration _retryDelay(http.Response response, int attempt) {
    final seconds = int.tryParse(response.headers['retry-after'] ?? '');
    if (seconds != null && seconds > 0) {
      return Duration(seconds: seconds.clamp(1, 15));
    }
    return _retryDelays[attempt];
  }

  bool _payloadHasImage(Map<String, dynamic> payload) {
    final messages = payload['messages'];
    if (messages is! List) return false;
    for (final message in messages) {
      if (message is! Map) continue;
      final content = message['content'];
      if (content is! List) continue;
      for (final part in content) {
        if (part is Map && part['type'] == 'image_url') return true;
      }
    }
    return false;
  }

  /// OpenRouter отвечает 404/400 «No endpoints found that support image input»,
  /// Groq и кастомные прокси — похожими формулировками про image/vision.
  bool _looksLikeVisionRejection(String body, int statusCode) {
    final lower = body.toLowerCase();
    const markers = [
      'image input',
      'image_url',
      'vision',
      'multimodal',
      'modality',
      'does not support image',
      'unsupported image',
      'not support images',
    ];
    if (markers.any(lower.contains)) return true;
    // Некоторые прокси отвечают просто 400/422 на запрос с картинкой.
    return statusCode == 422;
  }

  /// Проверка, что выбранная модель реально принимает изображения.
  ///
  /// Отправляет крошечный PNG: если провайдер отвергает картинку, вернётся
  /// [AiParserException] с `visionLikelyUnsupported = true`.
  Future<String> testVision({
    required AppSettings settings,
    required String apiKey,
  }) async {
    final model = settings.visionModelId.trim();
    if (model.isEmpty) {
      throw AiParserException('Укажите Model ID для фото в настройках.');
    }

    final reply = await _postChat(
      settings: settings,
      apiKey: apiKey,
      payload: {
        'model': model,
        'temperature': 0,
        'max_tokens': 32,
        'messages': [
          {
            'role': 'user',
            'content': [
              {'type': 'text', 'text': 'Ответь одним словом: видно?'},
              {
                'type': 'image_url',
                'image_url': {'url': 'data:image/png;base64,$_tinyPng'},
              },
            ],
          },
        ],
      },
    );

    final text = reply.content.trim();
    return text.isEmpty ? 'Модель приняла фото, но ответила без текста' : text;
  }

  /// 1×1 прозрачный PNG — минимальный валидный образ для проверки vision.
  static const String _tinyPng =
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

  String _errorMessage(String body, int statusCode) {
    if (statusCode == 429) {
      return 'Провайдер ограничил частоту запросов (429). У бесплатных моделей '
          'OpenRouter лимит около 50 запросов в сутки и общий лимит в минуту. '
          'Подождите минуту, смените модель или добавьте кредиты. '
          '${_providerDetail(body)}';
    }
    if (statusCode == 402) {
      return 'Провайдер просит оплату (402): закончились кредиты или модель '
          'стала платной. ${_providerDetail(body)}';
    }
    if (statusCode == 401 || statusCode == 403) {
      return 'Ключ не принят ($statusCode). Проверьте API Key и Base URL — '
          'ключ Groq не подойдёт к OpenRouter и наоборот. '
          '${_providerDetail(body)}';
    }
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error is Map && error['message'] is String) {
          return 'Ошибка $statusCode: ${error['message']}';
        }
        if (error is String) return 'Ошибка $statusCode: $error';
        if (decoded['message'] is String) {
          return 'Ошибка $statusCode: ${decoded['message']}';
        }
      }
    } catch (_) {
      // Тело не JSON — покажем начало как есть.
    }
    final snippet = body.trim();
    final short = snippet.length > 180
        ? '${snippet.substring(0, 180)}…'
        : snippet;
    return short.isEmpty
        ? 'Провайдер вернул HTTP $statusCode.'
        : 'HTTP $statusCode: $short';
  }

  String _providerDetail(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error is Map && error['message'] is String) {
          return 'Провайдер: ${error['message']}.';
        }
        if (decoded['message'] is String) {
          return 'Провайдер: ${decoded['message']}.';
        }
      }
    } catch (_) {
      // Тело не JSON — деталей нет.
    }
    return '';
  }

  ParsedMeal _parseAnswer(String raw) {
    final jsonText = _extractJson(raw);
    if (jsonText.trim().isEmpty) {
      throw AiParserException(
        'Модель вернула пустой ответ. Проверьте Model ID и лимит токенов — '
        'некоторым reasoning-моделям нужно больше max_tokens.',
      );
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(jsonText);
    } catch (_) {
      throw AiParserException('Не удалось разобрать JSON от модели.');
    }

    if (decoded is! Map<String, dynamic>) {
      throw AiParserException('Неожиданная структура ответа.');
    }

    final rawItems = decoded['items'];
    final items = <ParsedFoodItem>[];
    if (rawItems is List) {
      for (final rawItem in rawItems) {
        if (rawItem is! Map) continue;
        final item = _itemFromMap(rawItem.cast<String, dynamic>());
        if (item != null) items.add(item);
      }
    }

    final advice = decoded['advice'] is String
        ? (decoded['advice'] as String).trim()
        : null;

    if (items.isEmpty) {
      throw AiParserException(
        advice == null || advice.isEmpty
            ? 'Не удалось распознать блюда. Опишите состав точнее.'
            : advice,
      );
    }

    return ParsedMeal(items: items, advice: advice);
  }

  ParsedFoodItem? _itemFromMap(Map<String, dynamic> map) {
    final name = (map['name'] as String?)?.trim();
    final grams = _toDouble(map['grams']);
    if (name == null || name.isEmpty) return null;

    final protein = _toDouble(map['protein_g']) ?? 0;
    final fat = _toDouble(map['fat_g']) ?? 0;
    final carbs = _toDouble(map['carbs_g']) ?? 0;
    final fiber = _toDouble(map['fiber_g']) ?? 0;
    var kcal = _toDouble(map['kcal']) ?? 0;

    if (kcal <= 0 && (protein > 0 || fat > 0 || carbs > 0)) {
      kcal = protein * 4 + fat * 9 + carbs * 4;
    }

    final drinkKind =
        DrinkKind.tryFromCode(map['drink_kind']?.toString()) ??
        _guessDrinkKind(name);

    final portion = (grams == null || grams <= 0)
        ? (drinkKind == null ? FoodProduct.defaultPortionGrams : 250.0)
        : grams.clamp(1, 5000).toDouble();

    if (kcal <= 0 && drinkKind == null) {
      // Без калорий позиция бессмысленна — пропускаем. Напиток с 0 ккал
      // (вода, чай без сахара) оставляем.
      return null;
    }

    return ParsedFoodItem(
      name: name,
      grams: portion,
      facts: NutritionFacts(
        kcal: kcal,
        proteinG: protein,
        fatG: fat,
        carbsG: carbs,
        fiberG: fiber,
      ),
      drinkKind: drinkKind,
    );
  }

  /// Страховка, если модель не вернула drink_kind.
  DrinkKind? _guessDrinkKind(String name) {
    final text = name.toLowerCase();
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

    if (hasAny(const ['кола', 'cola', 'пепси', 'pepsi', 'спрайт', 'sprite'])) {
      return DrinkKind.soda;
    }
    if (hasAny(const ['сок', 'juice', 'нектар', 'nectar'])) {
      return DrinkKind.juice;
    }
    if (hasAny(const ['кофе', 'coffee', 'латте', 'latte', 'капучино'])) {
      return DrinkKind.coffee;
    }
    if (hasAny(const ['чай', 'tea'])) return DrinkKind.tea;
    if (hasAny(const ['вода', 'water'])) return DrinkKind.water;
    if (hasAny(const [
      'пиво',
      'beer',
      'вино',
      'wine',
      'водка',
      'vodka',
      'виски',
      'whisky',
      'whiskey',
    ])) {
      return DrinkKind.alcohol;
    }
    if (hasAny(const ['лимонад', 'lemonade', 'газировка'])) {
      return DrinkKind.soda;
    }
    return null;
  }

  String _extractJson(String raw) {
    final cleaned = raw.trim();
    final firstBrace = cleaned.indexOf('{');
    final lastBrace = cleaned.lastIndexOf('}');
    if (firstBrace == -1 || lastBrace <= firstBrace) return cleaned;
    return cleaned.substring(firstBrace, lastBrace + 1);
  }

  int? _toInt(Object? value) {
    if (value == null) return null;
    if (value is num) return value.toInt();
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      if (normalized == 'rest' || normalized == 'отдых') return null;
      return int.tryParse(normalized);
    }
    return null;
  }

  double? _toDouble(Object? value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    if (value is String) {
      final normalized = value.replaceAll(',', '.').trim();
      return double.tryParse(normalized);
    }
    return null;
  }

  String _systemPrompt(MealType mealType) =>
      '''
Ты — нутрициолог, который превращает описание еды и фото в строгий JSON.
Приём пищи: ${mealType.label}.

Верни РОВНО один JSON-объект без markdown, без пояснений и без текста вокруг:
{
  "items": [
    {
      "name": "название блюда на русском, кратко",
      "grams": 150,
      "kcal": 250,
      "protein_g": 20,
      "fat_g": 10,
      "carbs_g": 5,
      "fiber_g": 1,
      "drink_kind": null
    }
  ],
  "advice": "одно короткое предложение, как сбалансировать остаток дня"
}

Правила:
1. КБЖУ указывай для указанной граммовки, а не на 100 г.
2. Если вес не указан — оцени типичную порцию и укажи её в grams.
3. Несколько блюд на фото — отдельные позиции.
4. Числа — только числа, без единиц измерения и без строк.
5. Не добавляй поля сверх схемы.
6. Если еду распознать невозможно, верни items: [] и advice с просьбой уточнить.
7. Напитки (кола, сок, кофе, чай, вода, пиво, вино, лимонад) тоже добавляй
   в items. Для них grams — объём в мл, а drink_kind — одно из:
   "water", "coffee", "tea", "soda", "juice", "alcohol", "other".
   Для еды drink_kind: null. КБЖУ считай на весь указанный объём.
8. Воду и чай без сахара можно добавлять с kcal: 0 — это нормально.
''';

  static const String _scalePrompt = '''
Ты извлекаешь данные о теле со скриншота приложения умных весов
(Xiaomi Home, Mi Fit, Zepp и похожие).

Верни РОВНО один JSON-объект без markdown и без текста вокруг:
{
  "weight_kg": 75.6,
  "body_fat_pct": 18.9,
  "muscle_mass_kg": 44.3,
  "bmr_kcal": 1694,
  "visceral_fat": 7.0,
  "body_water_pct": 58.1,
  "note": "что именно нашёл на экране"
}

Правила:
1. weight_kg — крупное текущее значение веса в килограммах. Не путай с BMI,
   контролем веса и процентами.
2. body_fat_pct — процент жира (например, 18.9%), а не килограммы жира.
3. muscle_mass_kg — мышечная масса в килограммах, а не процент.
4. bmr_kcal — базальный метаболизм в ккал (например, 1694 ккал).
5. Если значения на экране нет — не добавляй поле или поставь null.
6. Числа — только числа, без единиц измерения.
''';
}

/// Разобранный ответ `/chat/completions` с диагностикой для пустых ответов.
class _StreamingCall {
  String? id;
  final StringBuffer name = StringBuffer();
  final StringBuffer arguments = StringBuffer();
}

class _ChatReply {
  const _ChatReply({
    required this.content,
    required this.model,
    this.finishReason,
    this.toolCalls = const [],
  });

  final String content;
  final String model;
  final String? finishReason;
  final List<_ToolCall> toolCalls;
}

class _ToolCall {
  const _ToolCall({
    required this.id,
    required this.name,
    required this.argumentsJson,
  });

  final String id;
  final String name;
  final String argumentsJson;

  Map<String, dynamic> get arguments {
    if (argumentsJson.trim().isEmpty) return const {};
    try {
      final decoded = jsonDecode(argumentsJson);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return decoded.cast<String, dynamic>();
    } catch (_) {
      // Модель иногда присылает невалидный JSON — инструмент получит пустые args.
    }
    return const {};
  }
}
