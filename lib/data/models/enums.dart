/// Пол пользователя: нужен для формулы BMR Миффлина — Сан Жеора.
enum Sex {
  male('male', 'Мужской'),
  female('female', 'Женский');

  const Sex(this.code, this.label);

  final String code;
  final String label;

  static Sex fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return Sex.male;
  }
}

/// Приём пищи внутри дня. [order] задаёт порядок вывода в дневнике.
enum MealType {
  breakfast('breakfast', 'Завтрак', 0),
  lunch('lunch', 'Обед', 1),
  dinner('dinner', 'Ужин', 2),
  snack('snack', 'Перекус', 3),
  drinks('drinks', 'Напитки', 4);

  const MealType(this.code, this.label, this.order);

  final String code;
  final String label;
  final int order;

  static MealType fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return MealType.snack;
  }
}

/// Вид напитка. Вода учитывается отдельно для виджета и нормы гидратации.
enum DrinkKind {
  water('water', 'Вода', 0),
  coffee('coffee', 'Кофе', 2),
  tea('tea', 'Чай', 1),
  soda('soda', 'Газировка', 42),
  juice('juice', 'Сок', 45),
  alcohol('alcohol', 'Алкоголь', 0),
  other('other', 'Другое', 0);

  const DrinkKind(this.code, this.label, this.defaultKcalPer100Ml);

  final String code;
  final String label;

  /// Ориентир для автоподстановки калорий; пользователь может изменить.
  final int defaultKcalPer100Ml;

  bool get isWater => this == DrinkKind.water;

  static DrinkKind? tryFromCode(String? code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return null;
  }

  static DrinkKind fromCode(String? code) {
    return tryFromCode(code) ?? DrinkKind.other;
  }
}

/// Откуда взялась запись о еде.
enum FoodSource {
  manual('manual', 'Вручную'),
  ai('ai', 'AI-распознавание'),
  barcode('barcode', 'Штрихкод'),
  favorite('favorite', 'Из избранного'),
  imported('imported', 'Импорт');

  const FoodSource(this.code, this.label);

  final String code;
  final String label;

  static FoodSource fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return FoodSource.manual;
  }
}

/// Источник замера тела.
enum MeasurementSource {
  manual('manual', 'Вручную'),
  smartScale('smart_scale', 'Умные весы'),
  screenshot('screenshot', 'Скриншот весов'),
  healthConnect('health_connect', 'Health Connect'),
  coach('coach', 'Тренер'),
  imported('imported', 'Импорт');

  const MeasurementSource(this.code, this.label);

  final String code;
  final String label;

  static MeasurementSource fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return MeasurementSource.manual;
  }
}

/// Пресет OpenAI-совместимого провайдера.
enum AiProviderPreset {
  openrouter('openrouter', 'OpenRouter'),
  groq('groq', 'Groq'),
  google('google', 'Google Gemini'),
  openai('openai', 'OpenAI'),
  deepseek('deepseek', 'DeepSeek'),
  mistral('mistral', 'Mistral'),
  xai('xai', 'xAI (Grok)'),
  together('together', 'Together AI'),
  fireworks('fireworks', 'Fireworks AI'),
  perplexity('perplexity', 'Perplexity'),
  cohere('cohere', 'Cohere'),
  cerebras('cerebras', 'Cerebras'),
  sambanova('sambanova', 'SambaNova'),
  dashscope('dashscope', 'Alibaba Qwen (DashScope)'),
  zhipu('zhipu', 'Zhipu GLM'),
  siliconflow('siliconflow', 'SiliconFlow'),
  github('github', 'GitHub Models'),
  custom('custom', 'Custom / прокси');

  const AiProviderPreset(this.code, this.label);

  final String code;
  final String label;

  static AiProviderPreset fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return AiProviderPreset.openrouter;
  }
}

/// Формат работы — нужен тренеру, чтобы выбирать дни тренировок.
enum WorkPattern {
  shift('shift', 'Смены'),
  fiveTwo('five_two', '5/2'),
  free('free', 'Свободный');

  const WorkPattern(this.code, this.label);

  final String code;
  final String label;

  static WorkPattern fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return WorkPattern.shift;
  }
}

/// Тема оформления, выбранная пользователем.
enum AppThemePreference {
  system('system', 'Системная'),
  light('light', 'Светлая'),
  dark('dark', 'Тёмная');

  const AppThemePreference(this.code, this.label);

  final String code;
  final String label;

  static AppThemePreference fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return AppThemePreference.system;
  }
}

/// Тип дня в рабочем графике.
enum WorkDayType {
  shift('shift', 'Смена'),
  dayOff('day_off', 'Выходной');

  const WorkDayType(this.code, this.label);

  final String code;
  final String label;

  static WorkDayType fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return WorkDayType.shift;
  }
}

/// Роль сообщения в чате с ИИ-тренером.
enum ChatRole {
  user('user'),
  assistant('assistant');

  const ChatRole(this.code);

  final String code;

  static ChatRole fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return ChatRole.assistant;
  }
}

/// Тип упражнения в домашней программе: повторы или удержание по времени.
enum ExerciseKind {
  reps('reps'),
  hold('hold'),
  warmup('warmup');

  const ExerciseKind(this.code);

  final String code;

  static ExerciseKind fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return ExerciseKind.reps;
  }
}

/// Куда отправлять облачные бэкапы.
enum BackupProvider {
  none('none', 'Не подключено'),
  webdav('webdav', 'WebDAV'),
  folder('folder', 'Папка');

  const BackupProvider(this.code, this.label);

  final String code;
  final String label;

  static BackupProvider fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    // Старые настройки Google Drive OAuth мигрируют в SAF-папку.
    if (code == 'google_drive') return BackupProvider.folder;
    return BackupProvider.none;
  }
}
