import 'package:flutter/foundation.dart';

import 'enums.dart';
import 'exercise.dart';
import 'map_codec.dart';

/// Пункт программы: упражнение с индивидуальными подходами и отдыхом.
@immutable
class WorkoutPlanItem {
  const WorkoutPlanItem({
    this.id,
    required this.programDay,
    required this.exerciseKey,
    required this.position,
    required this.sets,
    this.targetReps,
    this.targetSeconds,
    required this.restSeconds,
    this.note,
  });

  final int? id;
  final int programDay;
  final String exerciseKey;
  final int position;
  final int sets;
  final int? targetReps;
  final int? targetSeconds;
  final int restSeconds;
  final String? note;

  WorkoutPlanItem copyWith({
    int? id,
    int? programDay,
    String? exerciseKey,
    int? position,
    int? sets,
    int? targetReps,
    int? targetSeconds,
    int? restSeconds,
    String? note,
  }) {
    return WorkoutPlanItem(
      id: id ?? this.id,
      programDay: programDay ?? this.programDay,
      exerciseKey: exerciseKey ?? this.exerciseKey,
      position: position ?? this.position,
      sets: sets ?? this.sets,
      targetReps: targetReps ?? this.targetReps,
      targetSeconds: targetSeconds ?? this.targetSeconds,
      restSeconds: restSeconds ?? this.restSeconds,
      note: note ?? this.note,
    );
  }

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'program_day': programDay,
    'exercise_key': exerciseKey,
    'position': position,
    'sets': sets,
    'target_reps': targetReps,
    'target_seconds': targetSeconds,
    'rest_seconds': restSeconds,
    'note': note,
  };

  factory WorkoutPlanItem.fromMap(Map<String, Object?> map) => WorkoutPlanItem(
    id: intOrNull(map['id']),
    programDay: intOr(map['program_day'], 1),
    exerciseKey: stringOrNull(map['exercise_key']) ?? '',
    position: intOr(map['position']),
    sets: intOr(map['sets'], 3),
    targetReps: intOrNull(map['target_reps']),
    targetSeconds: intOrNull(map['target_seconds']),
    restSeconds: intOr(map['rest_seconds'], 90),
    note: stringOrNull(map['note']),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WorkoutPlanItem &&
          other.id == id &&
          other.programDay == programDay &&
          other.exerciseKey == exerciseKey &&
          other.position == position &&
          other.sets == sets &&
          other.targetReps == targetReps &&
          other.targetSeconds == targetSeconds &&
          other.restSeconds == restSeconds &&
          other.note == note;

  @override
  int get hashCode => Object.hash(
    id,
    programDay,
    exerciseKey,
    position,
    sets,
    targetReps,
    targetSeconds,
    restSeconds,
    note,
  );
}

/// Пункт программы вместе с упражнением — удобно для списка и тренировки.
@immutable
class WorkoutPlanEntry {
  const WorkoutPlanEntry({required this.item, required this.exercise});

  final WorkoutPlanItem item;
  final Exercise exercise;

  String get targetLabel {
    final seconds = item.targetSeconds ?? exercise.targetSeconds ?? 30;
    if (exercise.kind == ExerciseKind.warmup) {
      final minutes = (seconds / 60).ceil();
      return 'разминка · $minutes мин';
    }
    if (exercise.kind == ExerciseKind.hold) {
      return '${item.sets} × $seconds с';
    }
    return '${item.sets} × ${item.targetReps ?? exercise.targetReps ?? 10}';
  }

  WorkoutPlanEntry copyWith({WorkoutPlanItem? item, Exercise? exercise}) =>
      WorkoutPlanEntry(
        item: item ?? this.item,
        exercise: exercise ?? this.exercise,
      );
}
