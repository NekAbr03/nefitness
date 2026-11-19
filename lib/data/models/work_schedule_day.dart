import 'package:flutter/foundation.dart';

import 'enums.dart';
import 'map_codec.dart';

/// Один день рабочего графика: смена или выходной.
@immutable
class WorkScheduleDay {
  const WorkScheduleDay({
    required this.date,
    required this.type,
    this.note,
    required this.updatedAt,
  });

  /// Ключ дня `yyyy-MM-dd`.
  final String date;
  final WorkDayType type;
  final String? note;
  final DateTime updatedAt;

  bool get isShift => type == WorkDayType.shift;

  WorkScheduleDay copyWith({
    WorkDayType? type,
    String? note,
    DateTime? updatedAt,
  }) {
    return WorkScheduleDay(
      date: date,
      type: type ?? this.type,
      note: note ?? this.note,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() => {
    'date': date,
    'day_type': type.code,
    'note': note,
    'updated_at': dateToMs(updatedAt),
  };

  factory WorkScheduleDay.fromMap(Map<String, Object?> map) {
    return WorkScheduleDay(
      date: stringOrNull(map['date']) ?? '',
      type: WorkDayType.fromCode(stringOrNull(map['day_type'])),
      note: stringOrNull(map['note']),
      updatedAt: dateFrom(map['updated_at']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WorkScheduleDay &&
          other.date == date &&
          other.type == type &&
          other.note == note &&
          other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(date, type, note, updatedAt);
}
