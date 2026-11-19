import 'package:flutter/foundation.dart';

import 'enums.dart';

/// Результат распознавания графика смен со скриншота.
@immutable
class ParsedSchedule {
  const ParsedSchedule({
    required this.shifts,
    required this.daysOff,
    this.note,
  });

  /// Даты в формате `yyyy-MM-dd`.
  final List<String> shifts;
  final List<String> daysOff;
  final String? note;

  bool get isEmpty => shifts.isEmpty && daysOff.isEmpty;

  int get total => shifts.length + daysOff.length;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ParsedSchedule &&
          listEquals(other.shifts, shifts) &&
          listEquals(other.daysOff, daysOff) &&
          other.note == note;

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(shifts), Object.hashAll(daysOff), note);
}

/// Черновик дня графика для редактирования перед сохранением.
@immutable
class ScheduleDraftDay {
  const ScheduleDraftDay({required this.date, required this.type});

  final String date;
  final WorkDayType type;

  ScheduleDraftDay copyWith({WorkDayType? type}) =>
      ScheduleDraftDay(date: date, type: type ?? this.type);
}
