import 'package:flutter/foundation.dart';

import 'map_codec.dart';

/// День недели в расписании: тренировка (1/2) или отдых.
@immutable
class WorkoutWeekDay {
  const WorkoutWeekDay({
    required this.weekday,
    required this.programDay,
    this.note,
    required this.updatedAt,
  });

  /// 1 — понедельник … 7 — воскресенье (ISO).
  final int weekday;

  /// null — отдых.
  final int? programDay;
  final String? note;
  final DateTime updatedAt;

  bool get isRest => programDay == null;

  static const List<String> shortLabels = [
    'Пн',
    'Вт',
    'Ср',
    'Чт',
    'Пт',
    'Сб',
    'Вс',
  ];

  String get shortLabel =>
      weekday >= 1 && weekday <= 7 ? shortLabels[weekday - 1] : '?';

  WorkoutWeekDay copyWith({int? programDay, bool rest = false, String? note}) {
    return WorkoutWeekDay(
      weekday: weekday,
      programDay: rest ? null : (programDay ?? this.programDay),
      note: note ?? this.note,
      updatedAt: DateTime.now(),
    );
  }

  Map<String, Object?> toMap() => {
    'weekday': weekday,
    'program_day': programDay,
    'note': note,
    'updated_at': dateToMs(updatedAt),
  };

  factory WorkoutWeekDay.fromMap(Map<String, Object?> map) => WorkoutWeekDay(
    weekday: intOr(map['weekday'], 1),
    programDay: intOrNull(map['program_day']),
    note: stringOrNull(map['note']),
    updatedAt: dateFrom(map['updated_at']),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WorkoutWeekDay &&
          other.weekday == weekday &&
          other.programDay == programDay &&
          other.note == note &&
          other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(weekday, programDay, note, updatedAt);
}
