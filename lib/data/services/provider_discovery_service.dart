import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/ai_presets.dart';
import '../models/ai_model_info.dart';
import '../models/enums.dart';

class ModelDiscoveryException implements Exception {
  ModelDiscoveryException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Определяет провайдера по ключу/URL и читает живой список моделей
/// из `GET {baseUrl}/models`.
class ProviderDiscoveryService {
  ProviderDiscoveryService({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  static const Duration _timeout = Duration(seconds: 25);

  /// Известные семейства Groq, которые принимают изображения.
  static const List<String> _groqVisionHints = [
    'qwen',
    'vision',
    'llava',
    'maverick',
    'scout',
  ];

  /// Определяет провайдера по префиксу ключа и/или хосту Base URL.
  AiProviderPreset? detectPreset({
    required String apiKey,
    required String baseUrl,
  }) {
    final key = apiKey.trim();
    for (final preset in AiPreset.all) {
      for (final prefix in preset.keyPrefixes) {
        if (key.isNotEmpty && key.startsWith(prefix)) {
          return preset.preset;
        }
      }
    }

    final url = baseUrl.trim().toLowerCase();
    if (url.isNotEmpty) {
      for (final preset in AiPreset.all) {
        final host = preset.hostHint;
        if (host != null && host.isNotEmpty && url.contains(host)) {
          return preset.preset;
        }
      }
      return AiProviderPreset.custom;
    }
    return null;
  }

  /// Модели провайдера. Для OpenRouter список публичный, ключ всё равно
  /// отправляем — так работают и прокси, требующие авторизацию.
  Future<List<AiModelInfo>> fetchModels({
    required String baseUrl,
    required String apiKey,
  }) async {
    final normalized = _normalizeBaseUrl(baseUrl);
    if (normalized.isEmpty) {
      throw ModelDiscoveryException('Укажите Base URL провайдера.');
    }

    final uri = Uri.parse('$normalized/models');
    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              if (apiKey.trim().isNotEmpty)
                'Authorization': 'Bearer ${apiKey.trim()}',
              'Accept': 'application/json',
              'X-Title': 'neFitness',
            },
          )
          .timeout(_timeout);
    } catch (error) {
      throw ModelDiscoveryException(
        'Не удалось получить список моделей. Проверьте интернет, VPN или Base URL.',
      );
    }

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw ModelDiscoveryException(
        'Провайдер не принял ключ (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ModelDiscoveryException(
        'Провайдер вернул HTTP ${response.statusCode} на /models.',
        statusCode: response.statusCode,
      );
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      );
    } catch (_) {
      throw ModelDiscoveryException(
        'Провайдер вернул не JSON со списком моделей.',
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw ModelDiscoveryException('Неожиданный формат списка моделей.');
    }

    final rawList = decoded['data'];
    if (rawList is! List) {
      throw ModelDiscoveryException(
        'В ответе нет поля data со списком моделей.',
      );
    }

    final models = <AiModelInfo>[];
    for (final raw in rawList) {
      if (raw is! Map) continue;
      final id = raw['id'];
      if (id is! String || id.trim().isEmpty) continue;

      final architecture = raw['architecture'];
      final inputModalities = architecture is Map
          ? architecture['input_modalities']
          : null;
      var supportsImages = inputModalities is List
          ? inputModalities.contains('image')
          : false;
      if (!supportsImages && _looksLikeGroqVision(id)) {
        supportsImages = true;
      }

      final pricing = raw['pricing'];
      final promptPrice = pricing is Map
          ? _perMillion(pricing['prompt'])
          : null;
      final completionPrice = pricing is Map
          ? _perMillion(pricing['completion'])
          : null;
      final isFree =
          id.endsWith(':free') ||
          (promptPrice != null && promptPrice == 0) ||
          (completionPrice != null && completionPrice == 0);

      final rawId = id.trim();
      final normalizedId = rawId.startsWith('models/')
          ? rawId.substring('models/'.length)
          : rawId;
      models.add(
        AiModelInfo(
          id: normalizedId,
          name: raw['name'] is String ? raw['name'] as String : null,
          contextLength: _toInt(raw['context_length'] ?? raw['context_window']),
          supportsImages: supportsImages,
          isFree: isFree,
          promptPricePerMillion: promptPrice,
          completionPricePerMillion: completionPrice,
        ),
      );
    }

    models.sort((a, b) {
      if (a.isFree != b.isFree) return a.isFree ? -1 : 1;
      if (a.supportsImages != b.supportsImages) {
        return a.supportsImages ? -1 : 1;
      }
      return a.id.toLowerCase().compareTo(b.id.toLowerCase());
    });

    return models;
  }

  String _normalizeBaseUrl(String value) {
    var url = value.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    if (url.endsWith('/chat/completions')) {
      url = url.substring(0, url.length - '/chat/completions'.length);
    }
    return url;
  }

  bool _looksLikeGroqVision(String id) {
    final lower = id.toLowerCase();
    return _groqVisionHints.any(lower.contains);
  }

  double? _perMillion(Object? value) {
    final perToken = _toDouble(value);
    if (perToken == null) return null;
    return perToken * 1000000;
  }

  double? _toDouble(Object? value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim());
    return null;
  }

  int? _toInt(Object? value) {
    if (value == null) return null;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }
}
