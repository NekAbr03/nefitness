import 'package:flutter/foundation.dart';

import 'map_codec.dart';

/// Одна тренировка домашней программы за день.
///
/// Программа разбита на два дня (2/2), поэтому уникальность — пара
/// (`day`, `program_day`). Длительность не хранится, а считается из времени
/// старта и финиша, чтобы правка отметок не ломала цифры.
@immutable
class WorkoutSession {
  const WorkoutSession({
    this.id,
    required this.day,
    required this.programDay,
    required this.startedAt,
    this.finishedAt,
    this.note,
  }) : assert(
         programDay == 1 || programDay == 2,
         'programDay должен быть 1 или 2',
       );

  final int? id;
  final String day;
  final int programDay;
  final DateTime startedAt;
  final DateTime? finishedAt;
  final String? note;

  bool get isFinished => finishedAt != null;

  int? get durationSec => finishedAt?.difference(startedAt).inSeconds;

  WorkoutSession copyWith({
    int? id,
    String? day,
    int? programDay,
    DateTime? startedAt,
    DateTime? finishedAt,
    String? note,
  }) {
    return WorkoutSession(
      id: id ?? this.id,
      day: day ?? this.day,
      programDay: programDay ?? this.programDay,
      startedAt: startedAt ?? this.startedAt,
      finishedAt: finishedAt ?? this.finishedAt,
      note: note ?? this.note,
    );
  }

  Map<String, Object?> toMap({bool includeId = false}) => {
    if (includeId && id != null) 'id': id,
    'day': day,
    'program_day': programDay,
    'started_at': dateToMs(startedAt),
    'finished_at': dateToMsOrNull(finishedAt),
    'note': note,
  };

  factory WorkoutSession.fromMap(Map<String, Object?> map) => WorkoutSession(
    id: intOrNull(map['id']),
    day: stringOrNull(map['day']) ?? '',
    programDay: intOr(map['program_day'], 1),
    startedAt: dateFrom(map['started_at']),
    finishedAt: dateOrNull(map['finished_at']),
    note: stringOrNull(map['note']),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WorkoutSession &&
          other.id == id &&
          other.day == day &&
          other.programDay == programDay &&
          other.startedAt == startedAt &&
          other.finishedAt == finishedAt &&
          other.note == note;

  @override
  int get hashCode =>
      Object.hash(id, day, programDay, startedAt, finishedAt, note);
}
