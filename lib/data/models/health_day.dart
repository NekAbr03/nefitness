import 'package:flutter/foundation.dart';

import 'map_codec.dart';

/// Агрегат Health Connect за сутки: шаги, активные калории, сон.
///
/// Одна строка на день (`day` — первичный ключ), чтобы дашборд читал всё
/// одним запросом и не пересчитывал суммы по сырым точкам.
@immutable
class HealthDay {
  const HealthDay({
    required this.day,
    this.steps = 0,
    this.activeKcal = 0,
    this.sleepMinutes,
    this.sleepStart,
    this.sleepEnd,
    this.workoutCount = 0,
    this.workoutMinutes = 0,
    required this.syncedAt,
  });

  static const Object _unset = Object();

  final String day;
  final int steps;
  final double activeKcal;

  /// Длительность сна за сутки в минутах (может быть несколько сессий сна).
  final int? sleepMinutes;
  final DateTime? sleepStart;
  final DateTime? sleepEnd;

  /// Тренировки из Health Connect за день (GadgetBridge и часы).
  final int workoutCount;
  final int workoutMinutes;

  /// Когда последний раз успешно синхронизировались с Health Connect.
  final DateTime syncedAt;

  bool get isEmpty => steps == 0 && activeKcal == 0 && (sleepMinutes ?? 0) == 0;

  HealthDay copyWith({
    int? steps,
    double? activeKcal,
    Object? sleepMinutes = _unset,
    Object? sleepStart = _unset,
    Object? sleepEnd = _unset,
    int? workoutCount,
    int? workoutMinutes,
    DateTime? syncedAt,
  }) {
    return HealthDay(
      day: day,
      steps: steps ?? this.steps,
      activeKcal: activeKcal ?? this.activeKcal,
      sleepMinutes: identical(sleepMinutes, _unset)
          ? this.sleepMinutes
          : asIntOrNull(sleepMinutes),
      sleepStart: identical(sleepStart, _unset)
          ? this.sleepStart
          : sleepStart as DateTime?,
      sleepEnd: identical(sleepEnd, _unset)
          ? this.sleepEnd
          : sleepEnd as DateTime?,
      syncedAt: syncedAt ?? this.syncedAt,
    );
  }

  Map<String, Object?> toMap() => {
    'day': day,
    'steps': steps,
    'active_kcal': activeKcal,
    'sleep_minutes': sleepMinutes,
    'sleep_start': dateToMsOrNull(sleepStart),
    'sleep_end': dateToMsOrNull(sleepEnd),
    'workout_count': workoutCount,
    'workout_minutes': workoutMinutes,
    'synced_at': dateToMs(syncedAt),
  };

  factory HealthDay.fromMap(Map<String, Object?> map) => HealthDay(
    day: stringOrNull(map['day']) ?? '',
    steps: intOr(map['steps']),
    activeKcal: doubleOr(map['active_kcal']),
    sleepMinutes: intOrNull(map['sleep_minutes']),
    sleepStart: dateOrNull(map['sleep_start']),
    sleepEnd: dateOrNull(map['sleep_end']),
    workoutCount: intOr(map['workout_count']),
    workoutMinutes: intOr(map['workout_minutes']),
    syncedAt: dateFrom(map['synced_at']),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HealthDay &&
          other.day == day &&
          other.steps == steps &&
          other.activeKcal == activeKcal &&
          other.sleepMinutes == sleepMinutes &&
          other.sleepStart == sleepStart &&
          other.sleepEnd == sleepEnd &&
          other.workoutCount == workoutCount &&
          other.workoutMinutes == workoutMinutes &&
          other.syncedAt == syncedAt;

  @override
  int get hashCode => Object.hash(
    day,
    steps,
    activeKcal,
    sleepMinutes,
    sleepStart,
    sleepEnd,
    syncedAt,
  );
}
