import '../data/models/enums.dart';

/// Готовый пресет OpenAI-совместимого провайдера.
///
/// Все Base URL — официальные OpenAI-compatible endpoints. Модели подставлены
/// как разумные дефолты и всегда редактируемые: список моделей у провайдеров
/// меняется, а у части провайдеров `/models` не поддерживается.
class AiPreset {
  const AiPreset({
    required this.preset,
    required this.baseUrl,
    required this.textModelId,
    required this.visionModelId,
    required this.visionSuggestions,
    required this.keysUrl,
    required this.docsUrl,
    this.hostHint,
    this.keyPrefixes = const [],
  });

  final AiProviderPreset preset;
  final String baseUrl;
  final String textModelId;
  final String visionModelId;
  final List<String> visionSuggestions;
  final String keysUrl;
  final String docsUrl;

  /// Подстрока хоста для автоопределения по Base URL.
  final String? hostHint;

  /// Префиксы ключей для автоопределения.
  final List<String> keyPrefixes;

  static const AiPreset openRouter = AiPreset(
    preset: AiProviderPreset.openrouter,
    baseUrl: 'https://openrouter.ai/api/v1',
    textModelId: 'google/gemma-4-26b-a4b-it:free',
    visionModelId: 'google/gemma-4-31b-it:free',
    visionSuggestions: [
      'google/gemma-4-31b-it:free',
      'nvidia/nemotron-3.5-super-vl:free',
      'inclusionai/ling-3.2-flash:free',
    ],
    keysUrl: 'https://openrouter.ai/keys',
    docsUrl: 'https://openrouter.ai/docs',
    hostHint: 'openrouter.ai',
    keyPrefixes: ['sk-or-'],
  );

  static const AiPreset groq = AiPreset(
    preset: AiProviderPreset.groq,
    baseUrl: 'https://api.groq.com/openai/v1',
    textModelId: 'openai/gpt-oss-20b',
    visionModelId: 'qwen/qwen3.8-27b',
    visionSuggestions: ['qwen/qwen3.8-27b'],
    keysUrl: 'https://console.groq.com/keys',
    docsUrl: 'https://console.groq.com/docs/models',
    hostHint: 'api.groq.com',
    keyPrefixes: ['gsk_'],
  );

  static const AiPreset google = AiPreset(
    preset: AiProviderPreset.google,
    baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai',
    textModelId: 'gemini-3.6-flash',
    visionModelId: 'gemini-3.8-flash',
    visionSuggestions: [
      'gemini-3.8-flash',
      'gemini-3.6-flash',
      'gemini-3.5-flash-lite',
      'gemini-4-hydrogen',
    ],
    keysUrl: 'https://aistudio.google.com/apikey',
    docsUrl: 'https://ai.google.dev/gemini-api/docs/openai',
    hostHint: 'generativelanguage.googleapis.com',
    keyPrefixes: ['AIza'],
  );

  static const AiPreset openAi = AiPreset(
    preset: AiProviderPreset.openai,
    baseUrl: 'https://api.openai.com/v1',
    textModelId: 'gpt-4o-mini',
    visionModelId: 'gpt-4o',
    visionSuggestions: ['gpt-4o', 'gpt-4o-mini', 'gpt-4.1-mini'],
    keysUrl: 'https://platform.openai.com/api-keys',
    docsUrl: 'https://platform.openai.com/docs/api-reference',
    hostHint: 'api.openai.com',
    keyPrefixes: ['sk-proj-'],
  );

  static const AiPreset deepSeek = AiPreset(
    preset: AiProviderPreset.deepseek,
    baseUrl: 'https://api.deepseek.com/v1',
    textModelId: 'deepseek-chat',
    visionModelId: '',
    visionSuggestions: [],
    keysUrl: 'https://platform.deepseek.com/api_keys',
    docsUrl: 'https://api-docs.deepseek.com',
    hostHint: 'api.deepseek.com',
  );

  static const AiPreset mistral = AiPreset(
    preset: AiProviderPreset.mistral,
    baseUrl: 'https://api.mistral.ai/v1',
    textModelId: 'mistral-large-latest',
    visionModelId: 'pixtral-large-latest',
    visionSuggestions: ['pixtral-large-latest', 'pixtral-12b-2409'],
    keysUrl: 'https://console.mistral.ai/api-keys',
    docsUrl: 'https://docs.mistral.ai/api/',
    hostHint: 'api.mistral.ai',
  );

  static const AiPreset xAi = AiPreset(
    preset: AiProviderPreset.xai,
    baseUrl: 'https://api.x.ai/v1',
    textModelId: 'grok-3-mini',
    visionModelId: 'grok-2-vision-1212',
    visionSuggestions: ['grok-2-vision-1212'],
    keysUrl: 'https://console.x.ai',
    docsUrl: 'https://docs.x.ai/docs/overview',
    hostHint: 'api.x.ai',
    keyPrefixes: ['xai-'],
  );

  static const AiPreset together = AiPreset(
    preset: AiProviderPreset.together,
    baseUrl: 'https://api.together.xyz/v1',
    textModelId: 'meta-llama/Llama-3.3-70B-Instruct-Turbo',
    visionModelId: 'meta-llama/Llama-3.2-90B-Vision-Instruct-Turbo',
    visionSuggestions: [
      'meta-llama/Llama-3.2-90B-Vision-Instruct-Turbo',
      'Qwen/Qwen2.5-VL-72B-Instruct-Turbo',
    ],
    keysUrl: 'https://api.together.ai/settings/api-keys',
    docsUrl: 'https://docs.together.ai/docs/openai-api-compatibility',
    hostHint: 'api.together.xyz',
  );

  static const AiPreset fireworks = AiPreset(
    preset: AiProviderPreset.fireworks,
    baseUrl: 'https://api.fireworks.ai/inference/v1',
    textModelId: 'accounts/fireworks/models/llama-v3p3-70b-instruct',
    visionModelId: 'accounts/fireworks/models/llama-v3p2-90b-vision-instruct',
    visionSuggestions: [
      'accounts/fireworks/models/llama-v3p2-90b-vision-instruct',
    ],
    keysUrl: 'https://fireworks.ai/account/api-keys',
    docsUrl: 'https://docs.fireworks.ai/tools-sdks/openai-compatibility',
    hostHint: 'api.fireworks.ai',
    keyPrefixes: ['fw_'],
  );

  static const AiPreset perplexity = AiPreset(
    preset: AiProviderPreset.perplexity,
    baseUrl: 'https://api.perplexity.ai',
    textModelId: 'sonar-pro',
    visionModelId: '',
    visionSuggestions: [],
    keysUrl: 'https://www.perplexity.ai/settings/api',
    docsUrl: 'https://docs.perplexity.ai/api-reference/chat-completions',
    hostHint: 'api.perplexity.ai',
    keyPrefixes: ['pplx-'],
  );

  static const AiPreset cohere = AiPreset(
    preset: AiProviderPreset.cohere,
    baseUrl: 'https://api.cohere.ai/compatibility/v1',
    textModelId: 'command-r-plus',
    visionModelId: '',
    visionSuggestions: [],
    keysUrl: 'https://dashboard.cohere.com/api-keys',
    docsUrl: 'https://docs.cohere.com/v2/docs/compatibility-api',
    hostHint: 'api.cohere.ai',
  );

  static const AiPreset cerebras = AiPreset(
    preset: AiProviderPreset.cerebras,
    baseUrl: 'https://api.cerebras.ai/v1',
    textModelId: 'llama-3.3-70b',
    visionModelId: '',
    visionSuggestions: [],
    keysUrl: 'https://cloud.cerebras.ai',
    docsUrl: 'https://inference-docs.cerebras.ai',
    hostHint: 'api.cerebras.ai',
    keyPrefixes: ['csk-'],
  );

  static const AiPreset sambaNova = AiPreset(
    preset: AiProviderPreset.sambanova,
    baseUrl: 'https://api.sambanova.ai/v1',
    textModelId: 'Meta-Llama-3.3-70B-Instruct',
    visionModelId: 'Llama-3.2-90B-Vision-Instruct',
    visionSuggestions: ['Llama-3.2-90B-Vision-Instruct'],
    keysUrl: 'https://cloud.sambanova.ai/apis',
    docsUrl: 'https://docs.sambanova.ai/cloud/docs/get-started/overview',
    hostHint: 'api.sambanova.ai',
  );

  static const AiPreset dashScope = AiPreset(
    preset: AiProviderPreset.dashscope,
    baseUrl: 'https://dashscope-intl.aliyuncs.com/compatible-mode/v1',
    textModelId: 'qwen-plus',
    visionModelId: 'qwen-vl-max',
    visionSuggestions: ['qwen-vl-max', 'qwen-vl-plus'],
    keysUrl: 'https://bailian.console.aliyun.com',
    docsUrl:
        'https://www.alibabacloud.com/help/en/model-studio/compatibility-of-openai-with-dashscope',
    hostHint: 'dashscope',
  );

  static const AiPreset zhipu = AiPreset(
    preset: AiProviderPreset.zhipu,
    baseUrl: 'https://open.bigmodel.cn/api/paas/v4',
    textModelId: 'glm-4.5',
    visionModelId: 'glm-4.5v',
    visionSuggestions: ['glm-4.5v', 'glm-4v-plus'],
    keysUrl: 'https://bigmodel.cn/usercenter/apikeys',
    docsUrl: 'https://docs.bigmodel.cn/cn/guide/develop/openai/introduction',
    hostHint: 'bigmodel.cn',
  );

  static const AiPreset siliconFlow = AiPreset(
    preset: AiProviderPreset.siliconflow,
    baseUrl: 'https://api.siliconflow.cn/v1',
    textModelId: 'Qwen/Qwen3-8B',
    visionModelId: 'Qwen/Qwen2.5-VL-72B-Instruct',
    visionSuggestions: ['Qwen/Qwen2.5-VL-72B-Instruct'],
    keysUrl: 'https://cloud.siliconflow.cn/account/ak',
    docsUrl: 'https://docs.siliconflow.cn',
    hostHint: 'api.siliconflow.cn',
  );

  static const AiPreset githubModels = AiPreset(
    preset: AiProviderPreset.github,
    baseUrl: 'https://models.inference.ai.azure.com',
    textModelId: 'gpt-4o-mini',
    visionModelId: 'gpt-4o',
    visionSuggestions: ['gpt-4o', 'gpt-4o-mini'],
    keysUrl: 'https://github.com/settings/tokens',
    docsUrl: 'https://docs.github.com/en/github-models',
    hostHint: 'models.inference.ai.azure.com',
    keyPrefixes: ['ghp_', 'github_pat_'],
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

  static const List<AiPreset> all = [
    openRouter,
    groq,
    google,
    openAi,
    deepSeek,
    mistral,
    xAi,
    together,
    fireworks,
    perplexity,
    cohere,
    cerebras,
    sambaNova,
    dashScope,
    zhipu,
    siliconFlow,
    githubModels,
    custom,
  ];

  static AiPreset forPreset(AiProviderPreset preset) {
    for (final value in all) {
      if (value.preset == preset) return value;
    }
    return openRouter;
  }
}
