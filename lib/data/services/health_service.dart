import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:health/health.dart';

import '../../core/day_key.dart';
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

  static const List<HealthDataType> _readTypes = [
    HealthDataType.STEPS,
    HealthDataType.ACTIVE_ENERGY_BURNED,
    HealthDataType.SLEEP_SESSION,
    HealthDataType.WORKOUT,
  ];

  static const List<HealthDataAccess> _readAccess = [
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
        _readTypes,
        permissions: _readAccess,
      );
      return granted ?? false;
    } on PlatformException {
      return false;
    }
  }

  /// Показывает системный экран выдачи разрешений Health Connect.
  Future<bool> requestPermissions() async {
    try {
      await _ensureConfigured();
      return await _health.requestAuthorization(
        _readTypes,
        permissions: _readAccess,
      );
    } on PlatformException {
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
  /// Такой критерий работает и для обычной ночи (уснул вчера, встал сегодня),
  /// и для сменного графика (лёг утром, встал днём). GadgetBridge и разные
  /// часы пишут сон по-разному: сессией (`SLEEP_SESSION`), фазами
  /// (`SLEEP_ASLEEP`) или временем в постели — читаем все три типа, берём
  /// самый содержательный набор и объединяем пересекающиеся интервалы.
  Future<_SleepSummary> _sleep(String day) async {
    final windowStart = dayStart(day).subtract(const Duration(hours: 20));
    final windowEnd = dayEnd(day).add(const Duration(hours: 6));

    final points = await _health.getHealthDataFromTypes(
      types: const [
        HealthDataType.SLEEP_SESSION,
        HealthDataType.SLEEP_ASLEEP,
        HealthDataType.SLEEP_AWAKE_IN_BED,
      ],
      startTime: windowStart,
      endTime: windowEnd,
    );

    final sessions = <_Interval>[];
    final asleep = <_Interval>[];
    final inBed = <_Interval>[];

    for (final point in points) {
      // Берём только сон, завершившийся в этот локальный день.
      if (point.dateTo.isBefore(dayStart(day)) ||
          point.dateTo.isAfter(dayEnd(day))) {
        continue;
      }
      final interval = _Interval(point.dateFrom, point.dateTo);
      switch (point.type) {
        case HealthDataType.SLEEP_SESSION:
          sessions.add(interval);
        case HealthDataType.SLEEP_ASLEEP:
          asleep.add(interval);
        case HealthDataType.SLEEP_AWAKE_IN_BED:
          inBed.add(interval);
        default:
          break;
      }
    }

    final source = sessions.isNotEmpty
        ? sessions
        : asleep.isNotEmpty
        ? asleep
        : inBed;
    if (source.isEmpty) return const _SleepSummary();

    final merged = _merge(source, windowStart, windowEnd);
    if (merged.isEmpty) return const _SleepSummary();

    final minutes = merged.fold<int>(
      0,
      (sum, interval) => sum + interval.durationMinutes,
    );
    final capped = minutes.clamp(0, 16 * 60);

    return _SleepSummary(
      minutes: capped == 0 ? null : capped,
      start: merged.first.start,
      end: merged.last.end,
    );
  }

  /// Обрезает интервалы окном ночи и склеивает пересекающиеся.
  List<_Interval> _merge(
    List<_Interval> intervals,
    DateTime windowStart,
    DateTime windowEnd,
  ) {
    final clipped = <_Interval>[];
    for (final interval in intervals) {
      final start = interval.start.isBefore(windowStart)
          ? windowStart
          : interval.start;
      final end = interval.end.isAfter(windowEnd) ? windowEnd : interval.end;
      if (end.isAfter(start)) clipped.add(_Interval(start, end));
    }
    if (clipped.isEmpty) return const [];

    clipped.sort((a, b) => a.start.compareTo(b.start));
    final merged = <_Interval>[clipped.first];
    for (final interval in clipped.skip(1)) {
      final last = merged.last;
      if (!interval.start.isAfter(last.end)) {
        final extendedEnd = interval.end.isAfter(last.end)
            ? interval.end
            : last.end;
        merged[merged.length - 1] = _Interval(last.start, extendedEnd);
      } else {
        merged.add(interval);
      }
    }
    return merged;
  }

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

class _Interval {
  const _Interval(this.start, this.end);

  final DateTime start;
  final DateTime end;

  int get durationMinutes => end.difference(start).inMinutes;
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
