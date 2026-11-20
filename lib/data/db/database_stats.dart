import 'package:flutter/foundation.dart';

/// Сводка по локальной базе для диагностики и экрана настроек.
@immutable
class DatabaseStats {
  const DatabaseStats({
    required this.path,
    required this.schemaVersion,
    required this.sizeBytes,
    required this.productCount,
    required this.entryCount,
    required this.measurementCount,
    required this.healthDayCount,
    required this.workoutCount,
    required this.memoryCount,
    required this.calendarEventCount,
  });

  final String path;
  final int schemaVersion;
  final int sizeBytes;
  final int productCount;
  final int entryCount;
  final int measurementCount;
  final int healthDayCount;
  final int workoutCount;
  final int memoryCount;
  final int calendarEventCount;

  double get sizeMb => sizeBytes / (1024 * 1024);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DatabaseStats &&
          other.path == path &&
          other.schemaVersion == schemaVersion &&
          other.sizeBytes == sizeBytes &&
          other.productCount == productCount &&
          other.entryCount == entryCount &&
          other.measurementCount == measurementCount &&
          other.healthDayCount == healthDayCount &&
          other.workoutCount == workoutCount &&
          other.memoryCount == memoryCount &&
          other.calendarEventCount == calendarEventCount;

  @override
  int get hashCode => Object.hash(
    path,
    schemaVersion,
    sizeBytes,
    productCount,
    entryCount,
    measurementCount,
    healthDayCount,
    workoutCount,
    memoryCount,
    calendarEventCount,
  );
}
