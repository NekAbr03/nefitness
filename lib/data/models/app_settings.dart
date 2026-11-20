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
    this.calendarEnabled = false,
    this.calendarId,
    this.calendarName,
    this.calendarLastSyncAt,
    this.trainingRemindersEnabled = true,
    this.trainingReminderMinutes = 60,
    this.useCalendarShifts = true,
    this.backupProvider = BackupProvider.none,
    this.backupAuto = false,
    this.backupLastAt,
    this.backupKeep = 7,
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

  /// Android-календарь: читаем события и пишем тренировки.
  final bool calendarEnabled;
  final String? calendarId;
  final String? calendarName;
  final DateTime? calendarLastSyncAt;

  /// Локальные уведомления о тренировках и событие в календаре.
  final bool trainingRemindersEnabled;
  final int trainingReminderMinutes;

  /// Если true и календарь подключён, смены берутся из событий календаря,
  /// а ручной импорт графика не нужен.
  final bool useCalendarShifts;

  /// Облачный бэкап: провайдер, автозапуск и последняя успешная загрузка.
  final BackupProvider backupProvider;
  final bool backupAuto;
  final DateTime? backupLastAt;
  final int backupKeep;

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
    bool? calendarEnabled,
    Object? calendarId = _unset,
    Object? calendarName = _unset,
    Object? calendarLastSyncAt = _unset,
    bool? trainingRemindersEnabled,
    int? trainingReminderMinutes,
    bool? useCalendarShifts,
    BackupProvider? backupProvider,
    bool? backupAuto,
    Object? backupLastAt = _unset,
    int? backupKeep,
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
      calendarEnabled: calendarEnabled ?? this.calendarEnabled,
      calendarId: identical(calendarId, _unset)
          ? this.calendarId
          : calendarId as String?,
      calendarName: identical(calendarName, _unset)
          ? this.calendarName
          : calendarName as String?,
      calendarLastSyncAt: identical(calendarLastSyncAt, _unset)
          ? this.calendarLastSyncAt
          : calendarLastSyncAt as DateTime?,
      trainingRemindersEnabled:
          trainingRemindersEnabled ?? this.trainingRemindersEnabled,
      trainingReminderMinutes:
          trainingReminderMinutes ?? this.trainingReminderMinutes,
      useCalendarShifts: useCalendarShifts ?? this.useCalendarShifts,
      backupProvider: backupProvider ?? this.backupProvider,
      backupAuto: backupAuto ?? this.backupAuto,
      backupLastAt: identical(backupLastAt, _unset)
          ? this.backupLastAt
          : backupLastAt as DateTime?,
      backupKeep: backupKeep ?? this.backupKeep,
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
    'calendar_enabled': boolToInt(calendarEnabled),
    'calendar_id': calendarId,
    'calendar_name': calendarName,
    'calendar_last_sync_at': dateToMsOrNull(calendarLastSyncAt),
    'training_reminders_enabled': boolToInt(trainingRemindersEnabled),
    'training_reminder_minutes': trainingReminderMinutes,
    'use_calendar_shifts': boolToInt(useCalendarShifts),
    'backup_provider': backupProvider.code,
    'backup_auto': boolToInt(backupAuto),
    'backup_last_at': dateToMsOrNull(backupLastAt),
    'backup_keep': backupKeep,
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
      calendarEnabled: boolFrom(map['calendar_enabled']),
      calendarId: stringOrNull(map['calendar_id']),
      calendarName: stringOrNull(map['calendar_name']),
      calendarLastSyncAt: dateOrNull(map['calendar_last_sync_at']),
      trainingRemindersEnabled: map['training_reminders_enabled'] == null
          ? true
          : boolFrom(map['training_reminders_enabled']),
      trainingReminderMinutes: intOr(
        map['training_reminder_minutes'],
        60,
      ).clamp(0, 240).toInt(),
      useCalendarShifts: map['use_calendar_shifts'] == null
          ? true
          : boolFrom(map['use_calendar_shifts']),
      backupProvider: BackupProvider.fromCode(
        stringOrNull(map['backup_provider']),
      ),
      backupAuto: boolFrom(map['backup_auto']),
      backupLastAt: dateOrNull(map['backup_last_at']),
      backupKeep: intOr(map['backup_keep'], 7).clamp(1, 50).toInt(),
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
          other.calendarEnabled == calendarEnabled &&
          other.calendarId == calendarId &&
          other.calendarName == calendarName &&
          other.calendarLastSyncAt == calendarLastSyncAt &&
          other.trainingRemindersEnabled == trainingRemindersEnabled &&
          other.trainingReminderMinutes == trainingReminderMinutes &&
          other.useCalendarShifts == useCalendarShifts &&
          other.backupProvider == backupProvider &&
          other.backupAuto == backupAuto &&
          other.backupLastAt == backupLastAt &&
          other.backupKeep == backupKeep &&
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
    calendarEnabled,
    calendarId,
    calendarName,
    calendarLastSyncAt,
    trainingRemindersEnabled,
    trainingReminderMinutes,
    useCalendarShifts,
    backupProvider,
    backupAuto,
    backupLastAt,
    backupKeep,
    updatedAt,
  );
}
