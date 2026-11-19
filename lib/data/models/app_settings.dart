import 'package:flutter/foundation.dart';

import '../../core/ai_presets.dart';
import 'enums.dart';
import 'map_codec.dart';

/// Несекретные настройки приложения: провайдер AI, цели, тема.
///
/// API-ключ сюда не попадает — он лежит в `flutter_secure_storage`.
@immutable
class AppSettings {
  const AppSettings({
    required this.providerPreset,
    required this.baseUrl,
    required this.textModelId,
    required this.visionModelId,
    this.themePreference = AppThemePreference.system,
    this.onboardingDone = false,
    this.workStartHour = 10,
    this.workEndHour = 22,
    this.workPattern = WorkPattern.shift,
    this.lastHealthSyncAt,
    required this.updatedAt,
  });

  factory AppSettings.defaults({DateTime? now}) {
    final preset = AiPreset.openRouter;
    return AppSettings(
      providerPreset: preset.preset,
      baseUrl: preset.baseUrl,
      textModelId: preset.textModelId,
      visionModelId: preset.visionModelId,
      updatedAt: now ?? DateTime.now(),
    );
  }

  static const Object _unset = Object();

  final AiProviderPreset providerPreset;

  /// Полный base URL до `/chat/completions` (можно указать свой прокси).
  final String baseUrl;

  /// Быстрая текстовая модель для парсинга описания еды.
  final String textModelId;

  /// Мультимодальная модель для фото.
  final String visionModelId;

  final AppThemePreference themePreference;
  final bool onboardingDone;

  /// Рабочее окно: тренер ставит тренировки вне него.
  final int workStartHour;
  final int workEndHour;
  final WorkPattern workPattern;

  final DateTime? lastHealthSyncAt;
  final DateTime updatedAt;

  /// Провайдер настроен настолько, что запрос имеет смысл отправлять.
  /// Наличие ключа проверяется отдельно в secure storage.
  bool get isProviderConfigured =>
      baseUrl.trim().isNotEmpty && textModelId.trim().isNotEmpty;

  /// Chat-completions endpoint без хвостового слэша.
  Uri get chatCompletionsUri {
    final base = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final suffix = base.endsWith('/chat/completions')
        ? ''
        : '/chat/completions';
    return Uri.parse('$base$suffix');
  }

  /// Применяет пресет, сохраняя выбранную тему и флаги.
  AppSettings applyPreset(AiProviderPreset preset, {DateTime? now}) {
    final defaults = AiPreset.forPreset(preset);
    return copyWith(
      providerPreset: preset,
      baseUrl: defaults.baseUrl,
      textModelId: defaults.textModelId,
      visionModelId: defaults.visionModelId,
      updatedAt: now ?? DateTime.now(),
    );
  }

  AppSettings copyWith({
    AiProviderPreset? providerPreset,
    String? baseUrl,
    String? textModelId,
    String? visionModelId,
    AppThemePreference? themePreference,
    bool? onboardingDone,
    int? workStartHour,
    int? workEndHour,
    WorkPattern? workPattern,
    Object? lastHealthSyncAt = _unset,
    DateTime? updatedAt,
  }) {
    return AppSettings(
      providerPreset: providerPreset ?? this.providerPreset,
      baseUrl: baseUrl ?? this.baseUrl,
      textModelId: textModelId ?? this.textModelId,
      visionModelId: visionModelId ?? this.visionModelId,
      themePreference: themePreference ?? this.themePreference,
      onboardingDone: onboardingDone ?? this.onboardingDone,
      workStartHour: workStartHour ?? this.workStartHour,
      workEndHour: workEndHour ?? this.workEndHour,
      workPattern: workPattern ?? this.workPattern,
      lastHealthSyncAt: identical(lastHealthSyncAt, _unset)
          ? this.lastHealthSyncAt
          : lastHealthSyncAt as DateTime?,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() => {
    'id': singletonId,
    'provider_preset': providerPreset.code,
    'base_url': baseUrl,
    'text_model_id': textModelId,
    'vision_model_id': visionModelId,
    'theme_preference': themePreference.code,
    'onboarding_done': boolToInt(onboardingDone),
    'last_health_sync_at': dateToMsOrNull(lastHealthSyncAt),
    'updated_at': dateToMs(updatedAt),
  };

  factory AppSettings.fromMap(Map<String, Object?> map) {
    final fallback = AppSettings.defaults();
    return AppSettings(
      providerPreset: AiProviderPreset.fromCode(
        stringOrNull(map['provider_preset']),
      ),
      baseUrl: stringOrNull(map['base_url']) ?? fallback.baseUrl,
      textModelId: stringOrNull(map['text_model_id']) ?? fallback.textModelId,
      visionModelId:
          stringOrNull(map['vision_model_id']) ?? fallback.visionModelId,
      themePreference: AppThemePreference.fromCode(
        stringOrNull(map['theme_preference']),
      ),
      onboardingDone: boolFrom(map['onboarding_done']),
      workStartHour: intOr(map['work_start_hour'], 10),
      workEndHour: intOr(map['work_end_hour'], 22),
      workPattern: WorkPattern.fromCode(stringOrNull(map['work_pattern'])),
      lastHealthSyncAt: dateOrNull(map['last_health_sync_at']),
      updatedAt: dateOrNull(map['updated_at']) ?? DateTime.now(),
    );
  }

  static const int singletonId = 1;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppSettings &&
          other.providerPreset == providerPreset &&
          other.baseUrl == baseUrl &&
          other.textModelId == textModelId &&
          other.visionModelId == visionModelId &&
          other.themePreference == themePreference &&
          other.onboardingDone == onboardingDone &&
          other.workStartHour == workStartHour &&
          other.workEndHour == workEndHour &&
          other.workPattern == workPattern &&
          other.lastHealthSyncAt == lastHealthSyncAt &&
          other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(
    providerPreset,
    baseUrl,
    textModelId,
    visionModelId,
    themePreference,
    onboardingDone,
    lastHealthSyncAt,
    updatedAt,
  );
}
