import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:health/health.dart';

import '../../core/day_key.dart';
import '../../core/sleep_stats.dart';
import '../db/app_database.dart';
import '../models/dashboard_data.dart';
import '../models/health_day.dart';

/// Результат одной синхронизации: статус для карточки и сами данные.
class HealthSyncResult {
  const HealthSyncResult(this.status, {this.health});

  final HealthSyncStatus status;
  final HealthDay? health;
}

/// Чтение Health Connect: шаги, активные калории и сон за сутки.
///
/// Пишем только чтение — приложение ничего не добавляет в Health Connect,
/// поэтому в манифесте нет WRITE-разрешений.
class HealthService {
  HealthService({Health? health}) : _health = health ?? Health();

  // SLEEP_IN_BED намеренно не запрашиваем: в health 13.3.2 его нет в
  // HealthConstants.mapToType, из-за чего preparePermissionsList падает,
  // а hasPermissions/requestAuthorization возвращают false.
  static const List<HealthDataType> readTypes = [
    HealthDataType.STEPS,
    HealthDataType.ACTIVE_ENERGY_BURNED,
    HealthDataType.SLEEP_SESSION,
    HealthDataType.SLEEP_ASLEEP,
    HealthDataType.SLEEP_AWAKE,
    HealthDataType.SLEEP_AWAKE_IN_BED,
    HealthDataType.SLEEP_DEEP,
    HealthDataType.SLEEP_LIGHT,
    HealthDataType.SLEEP_REM,
    HealthDataType.SLEEP_OUT_OF_BED,
    HealthDataType.SLEEP_UNKNOWN,
    HealthDataType.WORKOUT,
  ];

  static const List<HealthDataAccess> _readAccess = [
    HealthDataAccess.READ,
    HealthDataAccess.READ,
    HealthDataAccess.READ,
    HealthDataAccess.READ,
    HealthDataAccess.READ,
    HealthDataAccess.READ,
    HealthDataAccess.READ,
    HealthDataAccess.READ,
    HealthDataAccess.READ,
    HealthDataAccess.READ,
    HealthDataAccess.READ,
    HealthDataAccess.READ,
  ];

  final Health _health;
  bool _configured = false;

  Future<void> _ensureConfigured() async {
    if (_configured) return;
    await _health.configure();
    _configured = true;
  }

  /// На Android Health Connect может быть не установлен (Android 13 и ниже).
  Future<bool> isAvailable() async {
    if (!Platform.isAndroid) return false;
    try {
      await _ensureConfigured();
      return await _health.isHealthConnectAvailable();
    } on PlatformException {
      return false;
    }
  }

  Future<bool> hasPermissions() async {
    try {
      await _ensureConfigured();
      final granted = await _health.hasPermissions(
        readTypes,
        permissions: _readAccess,
      );
      return granted ?? false;
    } on PlatformException {
      return false;
    } catch (_) {
      // Плагин может бросить не PlatformException при несовместимом типе HC.
      return false;
    }
  }

  /// Показывает системный экран выдачи разрешений Health Connect.
  ///
  /// [force] сначала отзывает доступ, чтобы Android показал диалог заново,
  /// даже если приложение считает разрешения уже выданными.
  Future<bool> requestPermissions({bool force = false}) async {
    try {
      await _ensureConfigured();
      if (force && Platform.isAndroid) {
        await _health.revokePermissions();
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
      return await _health.requestAuthorization(
        readTypes,
        permissions: _readAccess,
      );
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Читает данные за [day] и сохраняет агрегат в SQLite.
  Future<HealthSyncResult> syncDay(AppDatabase db, String day) async {
    if (!await isAvailable()) {
      return const HealthSyncResult(HealthSyncStatus.unavailable);
    }
    if (!await hasPermissions()) {
      return const HealthSyncResult(HealthSyncStatus.permissionDenied);
    }

    try {
      final healthDay = await readDay(day);
      await db.health.upsert(healthDay);
      await db.settings.touchHealthSync(healthDay.syncedAt);
      return HealthSyncResult(HealthSyncStatus.synced, health: healthDay);
    } catch (_) {
      return const HealthSyncResult(HealthSyncStatus.error);
    }
  }

  Future<HealthDay> readDay(String day) async {
    await _ensureConfigured();

    final now = DateTime.now();
    final start = dayStart(day);
    final plannedEnd = dayEnd(day);
    final end = now.isBefore(plannedEnd) ? now : plannedEnd;

    final steps = end.isAfter(start)
        ? await _health.getTotalStepsInInterval(start, end) ?? 0
        : 0;
    final activeKcal = await _activeKcal(start, end);
    final sleep = await _sleep(day);
    final workouts = await _workouts(start, end);

    return HealthDay(
      day: day,
      steps: steps < 0 ? 0 : steps,
      activeKcal: activeKcal,
      sleepMinutes: sleep.minutes,
      sleepStart: sleep.start,
      sleepEnd: sleep.end,
      workoutCount: workouts.count,
      workoutMinutes: workouts.minutes,
      syncedAt: now,
    );
  }

  /// Сумма активных калорий. Если данные пишут несколько источников
  /// (телефон и часы), берём максимум, чтобы не сложить одно и то же дважды.
  Future<double> _activeKcal(DateTime start, DateTime end) async {
    if (!end.isAfter(start)) return 0;
    final points = await _health.getHealthDataFromTypes(
      types: [HealthDataType.ACTIVE_ENERGY_BURNED],
      startTime: start,
      endTime: end,
    );

    final bySource = <String, double>{};
    for (final point in points) {
      final value = point.value;
      if (value is! NumericHealthValue) continue;
      final kcal = value.numericValue.toDouble();
      if (kcal <= 0) continue;
      bySource.update(
        point.sourceName,
        (current) => current + kcal,
        ifAbsent: () => kcal,
      );
    }
    if (bySource.isEmpty) return 0;
    return bySource.values.reduce(math.max);
  }

  /// Сон, который закончился в выбранный день.
  ///
  /// Health Connect хранит и сессию целиком, и её фазы. Сессия включает
  /// ночные пробуждения, поэтому для длительности берём фазы сна, а сессию —
  /// для границ «отбой/подъём». Логика агрегации и дедупликация источников —
  /// в [aggregateSleep].
  Future<_SleepSummary> _sleep(String day) async {
    final start = dayStart(day).subtract(const Duration(hours: 20));
    final end = dayEnd(day).add(const Duration(hours: 6));
    final points = await _readSleepPoints(start, end);

    final records = <SleepRecord>[];
    for (final point in points) {
      final kind = _sleepKind(point.type);
      if (kind == null) continue;
      records.add(
        SleepRecord(
          source: point.sourceName,
          kind: kind,
          start: point.dateFrom,
          end: point.dateTo,
        ),
      );
    }

    final stats = aggregateSleep(
      records,
      dayStart: dayStart(day),
      dayEnd: dayEnd(day),
    );
    return _SleepSummary(
      minutes: stats.minutes,
      start: stats.start,
      end: stats.end,
    );
  }

  /// Читает сон, постепенно сужая набор типов.
  ///
  /// Разные версии Health Connect поддерживают разные stage-типы. Если
  /// полный набор падает, пробуем сессию + основные фазы, затем только сессию,
  /// чтобы отсутствие одного типа не лишало пользователя всего сна.
  Future<List<HealthDataPoint>> _readSleepPoints(
    DateTime start,
    DateTime end,
  ) async {
    const full = [
      HealthDataType.SLEEP_SESSION,
      HealthDataType.SLEEP_ASLEEP,
      HealthDataType.SLEEP_AWAKE,
      HealthDataType.SLEEP_AWAKE_IN_BED,
      HealthDataType.SLEEP_DEEP,
      HealthDataType.SLEEP_LIGHT,
      HealthDataType.SLEEP_REM,
      HealthDataType.SLEEP_OUT_OF_BED,
      HealthDataType.SLEEP_UNKNOWN,
    ];
    const basic = [
      HealthDataType.SLEEP_SESSION,
      HealthDataType.SLEEP_ASLEEP,
      HealthDataType.SLEEP_AWAKE,
    ];

    try {
      return await _health.getHealthDataFromTypes(
        types: full,
        startTime: start,
        endTime: end,
      );
    } catch (_) {
      // Ниже — более совместимый набор.
    }
    try {
      return await _health.getHealthDataFromTypes(
        types: basic,
        startTime: start,
        endTime: end,
      );
    } catch (_) {
      // Последний шанс — только сессия.
    }
    return _health.getHealthDataFromTypes(
      types: const [HealthDataType.SLEEP_SESSION],
      startTime: start,
      endTime: end,
    );
  }

  SleepKind? _sleepKind(HealthDataType type) => switch (type) {
    HealthDataType.SLEEP_SESSION => SleepKind.session,
    HealthDataType.SLEEP_ASLEEP => SleepKind.asleep,
    HealthDataType.SLEEP_DEEP => SleepKind.deep,
    HealthDataType.SLEEP_LIGHT => SleepKind.light,
    HealthDataType.SLEEP_REM => SleepKind.rem,
    HealthDataType.SLEEP_UNKNOWN => SleepKind.unknown,
    HealthDataType.SLEEP_AWAKE ||
    HealthDataType.SLEEP_AWAKE_IN_BED => SleepKind.awake,
    HealthDataType.SLEEP_IN_BED => SleepKind.inBed,
    HealthDataType.SLEEP_OUT_OF_BED => SleepKind.outOfBed,
    _ => null,
  };

  /// Тренировки из Health Connect (GadgetBridge пишет их как exercise sessions).
  ///
  /// Считаем сессии, пересекающиеся с текущим днём, и суммируем их длительность.
  Future<_WorkoutSummary> _workouts(DateTime start, DateTime end) async {
    if (!end.isAfter(start)) return const _WorkoutSummary();

    final points = await _health.getHealthDataFromTypes(
      types: const [HealthDataType.WORKOUT],
      startTime: start,
      endTime: end,
    );

    var count = 0;
    var minutes = 0;
    for (final point in points) {
      final from = point.dateFrom.isBefore(start) ? start : point.dateFrom;
      final to = point.dateTo.isAfter(end) ? end : point.dateTo;
      final duration = to.difference(from).inMinutes;
      if (duration <= 0) continue;
      count++;
      minutes += duration;
    }

    return _WorkoutSummary(count: count, minutes: minutes);
  }
}

class _SleepSummary {
  const _SleepSummary({this.minutes, this.start, this.end});

  final int? minutes;
  final DateTime? start;
  final DateTime? end;
}

class _WorkoutSummary {
  const _WorkoutSummary({this.count = 0, this.minutes = 0});

  final int count;
  final int minutes;
}
