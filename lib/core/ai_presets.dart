import '../data/models/enums.dart';

/// Готовый пресет OpenAI-совместимого провайдера.
///
/// Значения проверены по публичным спискам бесплатных моделей на 19.11.2026:
/// у OpenRouter бесплатные модели помечены суффиксом `:free`, у Groq бесплатный
/// тариф работает на gpt-oss и qwen. Все поля редактируемые — в том числе
/// Base URL, чтобы указать свой прокси-домен, если провайдер недоступен
/// напрямую из страны пользователя.
class AiPreset {
  const AiPreset({
    required this.preset,
    required this.baseUrl,
    required this.textModelId,
    required this.visionModelId,
    required this.visionSuggestions,
    required this.keysUrl,
    required this.docsUrl,
  });

  final AiProviderPreset preset;
  final String baseUrl;
  final String textModelId;
  final String visionModelId;

  /// Модели, которые точно принимают изображения. Показываются чипами
  /// в настройках, чтобы не отправить фото в текстовую модель.
  final List<String> visionSuggestions;

  final String keysUrl;
  final String docsUrl;

  static const AiPreset openRouter = AiPreset(
    preset: AiProviderPreset.openrouter,
    baseUrl: 'https://openrouter.ai/api/v1',
    textModelId: 'google/gemma-4-26b-a4b-it:free',
    visionModelId: 'google/gemma-4-31b-it:free',
    visionSuggestions: [
      'google/gemma-4-31b-it:free',
      'nvidia/nemotron-3.5-super-vl:free',
      'inclusionai/ling-3.2-flash:free',
      'nvidia/nemotron-3-nano-omni-30b-a3b-reasoning:free',
    ],
    keysUrl: 'https://openrouter.ai/keys',
    docsUrl: 'https://openrouter.ai/docs',
  );

  static const AiPreset groq = AiPreset(
    preset: AiProviderPreset.groq,
    baseUrl: 'https://api.groq.com/openai/v1',
    textModelId: 'openai/gpt-oss-20b',
    visionModelId: 'qwen/qwen3.8-27b',
    visionSuggestions: ['qwen/qwen3.8-27b'],
    keysUrl: 'https://console.groq.com/keys',
    docsUrl: 'https://console.groq.com/docs/models',
  );

  static const AiPreset custom = AiPreset(
    preset: AiProviderPreset.custom,
    baseUrl: '',
    textModelId: '',
    visionModelId: '',
    visionSuggestions: [],
    keysUrl: '',
    docsUrl: '',
  );

  static const List<AiPreset> all = [openRouter, groq, custom];

  static AiPreset forPreset(AiProviderPreset preset) {
    for (final value in all) {
      if (value.preset == preset) return value;
    }
    return openRouter;
  }
}
