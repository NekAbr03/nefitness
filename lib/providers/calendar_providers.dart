import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/work_day_detector.dart';
import '../data/db/app_database.dart';
import '../data/models/app_settings.dart';
import '../data/models/calendar_event.dart';
import '../data/models/enums.dart';
import '../data/services/calendar_service.dart';
import '../data/services/calendar_sync_service.dart';
import '../data/services/training_notification_service.dart';
import 'app_providers.dart';
import 'settings_providers.dart';

final calendarServiceProvider = Provider<CalendarService>(
  (ref) => CalendarService(),
);

/// Синхронизация кэша. Ошибки не роняют чат и настройки: календарь —
/// вспомогательный источник, а не обязательный.
final calendarSyncProvider = FutureProvider<int>((ref) async {
  final database = ref.watch(appDatabaseProvider);
  final service = CalendarSyncService(
    database,
    ref.watch(calendarServiceProvider),
  );
  try {
    return await service.sync();
  } catch (_) {
    return 0;
  }
});

/// Календари, доступные для чтения и записи.
final calendarSourcesProvider = FutureProvider<List<CalendarSource>>((
  ref,
) async {
  final service = ref.watch(calendarServiceProvider);
  if (!await service.hasPermissions()) return const [];
  try {
    return await service.listCalendars();
  } catch (_) {
    return const [];
  }
});

/// Ближайшие события из локального кэша (для экрана настроек и дашборда).
final calendarEventsProvider = FutureProvider<List<CalendarEvent>>((ref) async {
  await ref.watch(calendarSyncProvider.future);
  final database = ref.watch(appDatabaseProvider);
  final now = DateTime.now();
  return database.calendar.between(now, now.add(const Duration(days: 14)));
});

/// Смена/выходной по событиям Android-календаря на конкретный день.
///
/// Если события не похожи на смену или выходной, возвращает null:
/// лучше не показать бейдж, чем показать неверный.
final calendarWorkDayProvider = FutureProvider.family<WorkDayType?, String>((
  ref,
  day,
) async {
  final settings = await ref.watch(settingsControllerProvider.future);
  if (!settings.calendarEnabled || !settings.useCalendarShifts) return null;
  await ref.watch(calendarEventsProvider.future);
  final events = await ref.watch(appDatabaseProvider).calendar.forDay(day);
  return detectCalendarWorkDay(events);
});

final calendarActionsProvider = Provider<CalendarActions>(CalendarActions.new);

class CalendarActions {
  CalendarActions(this._ref);

  final Ref _ref;

  CalendarService get _service => _ref.read(calendarServiceProvider);
  AppDatabase get _database => _ref.read(appDatabaseProvider);

  Future<void> enable() async {
    final granted = await _service.ensurePermissions();
    if (!granted) {
      throw const CalendarException(
        'Нужно разрешение на чтение и запись календаря. Его можно выдать в '
        'настройках Android.',
      );
    }
    final sources = await _service.listCalendars();
    final writable = sources.where((source) => source.isWritable).toList();
    if (writable.isEmpty) {
      throw const CalendarException(
        'На телефоне нет календаря, доступного для записи. Добавьте аккаунт '
        'в приложении «Календарь» и повторите.',
      );
    }
    final selected = _pickDefault(writable);
    await _updateSettings(
      (settings) => settings.copyWith(
        calendarEnabled: true,
        calendarId: selected.id,
        calendarName: selected.name,
        calendarLastSyncAt: null,
      ),
    );
    await TrainingNotifications.instance.ensurePermissions();
    await _syncNow();
  }

  Future<void> disable() async {
    await _updateSettings(
      (settings) =>
          settings.copyWith(calendarEnabled: false, calendarLastSyncAt: null),
    );
    await _database.calendar.clear();
    await TrainingNotifications.instance.cancelAll();
    _refresh();
  }

  Future<void> selectCalendar(CalendarSource source) async {
    if (!source.isWritable) {
      throw const CalendarException(
        'В этот календарь нельзя добавлять события',
      );
    }
    await _updateSettings(
      (settings) =>
          settings.copyWith(calendarId: source.id, calendarName: source.name),
    );
    _refresh();
  }

  Future<void> setTrainingReminders(bool enabled) async {
    if (enabled) {
      final granted = await TrainingNotifications.instance.ensurePermissions();
      if (!granted) {
        throw const CalendarException(
          'Разрешите уведомления в настройках Android, иначе напоминание '
          'не сможет появиться.',
        );
      }
    } else {
      await TrainingNotifications.instance.cancelAll();
    }
    await _updateSettings(
      (settings) => settings.copyWith(trainingRemindersEnabled: enabled),
    );
    _refresh();
  }

  Future<void> setReminderMinutes(int minutes) async {
    final safe = minutes.clamp(0, 240).toInt();
    await _updateSettings(
      (settings) => settings.copyWith(trainingReminderMinutes: safe),
    );
    _refresh();
  }

  Future<int> syncNow() => _syncNow();

  Future<int> _syncNow() async {
    final service = CalendarSyncService(_database, _service);
    final count = await service.sync(force: true);
    _refresh();
    return count;
  }

  /// Создаёт событие и возвращает его id в системном календаре.
  Future<String> addEvent({
    required DateTime start,
    required int durationMinutes,
    required String title,
    String? description,
    String? location,
    int? reminderMinutes,
  }) async {
    final settings = await _ref.read(settingsControllerProvider.future);
    if (!settings.calendarEnabled) {
      throw const CalendarException(
        'Календарь не подключён. Включите его в Настройках → Календарь.',
      );
    }
    if (!await _service.ensurePermissions()) {
      throw const CalendarException(
        'Нет доступа к календарю. Разрешите его в настройках Android.',
      );
    }

    var calendarId = settings.calendarId;
    var calendarName = settings.calendarName;
    if (calendarId == null || calendarId.isEmpty) {
      final sources = (await _service.listCalendars())
          .where((source) => source.isWritable)
          .toList();
      if (sources.isEmpty) {
        throw const CalendarException(
          'Нет календаря для записи. Добавьте аккаунт в приложении «Календарь».',
        );
      }
      final selected = _pickDefault(sources);
      calendarId = selected.id;
      calendarName = selected.name;
      await _updateSettings(
        (value) =>
            value.copyWith(calendarId: calendarId, calendarName: calendarName),
      );
    }

    final safeDuration = durationMinutes.clamp(15, 240).toInt();
    final end = start.add(Duration(minutes: safeDuration));
    final minutes =
        reminderMinutes ??
        (settings.trainingRemindersEnabled
            ? settings.trainingReminderMinutes
            : 0);

    final eventId = await _service.insertEvent(
      calendarId: calendarId,
      title: title,
      start: start,
      end: end,
      description: description,
      location: location,
      reminderMinutes: minutes,
    );

    if (minutes > 0) {
      await TrainingNotifications.instance.scheduleTraining(
        key: 'calendar_$eventId',
        start: start,
        title: title,
        body: _reminderBody(start, minutes),
        minutesBefore: minutes,
      );
    }

    await _syncNow();
    return eventId;
  }

  String _reminderBody(DateTime start, int minutes) {
    final clock =
        '${start.hour.toString().padLeft(2, '0')}:'
        '${start.minute.toString().padLeft(2, '0')}';
    return 'Начало в $clock. Напоминание за $minutes мин.';
  }

  CalendarSource _pickDefault(List<CalendarSource> sources) {
    for (final source in sources) {
      if (source.isPrimary) return source;
    }
    return sources.first;
  }

  Future<void> _updateSettings(
    AppSettings Function(AppSettings settings) transform,
  ) {
    return _ref.read(settingsControllerProvider.notifier).updateWith(transform);
  }

  void _refresh() {
    _ref.invalidate(calendarSyncProvider);
    _ref.invalidate(calendarSourcesProvider);
    _ref.invalidate(calendarEventsProvider);
    _ref.invalidate(databaseStatsProvider);
  }
}
