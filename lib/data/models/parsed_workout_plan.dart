import 'package:flutter/foundation.dart';

import 'enums.dart';

/// Упражнение, предложенное ИИ для плана тренировки.
@immutable
class ParsedExercise {
  const ParsedExercise({
    required this.name,
    required this.instructions,
    required this.kind,
    required this.sets,
    this.reps,
    this.seconds,
    required this.restSeconds,
  });

  final String name;
  final String instructions;
  final ExerciseKind kind;
  final int sets;
  final int? reps;
  final int? seconds;
  final int restSeconds;

  String get targetLabel => kind == ExerciseKind.hold
      ? '$sets × ${seconds ?? 30} с'
      : '$sets × ${reps ?? 10}';
}

/// Готовый план от тренера до сохранения в базу.
@immutable
class ParsedWorkoutPlan {
  const ParsedWorkoutPlan({required this.items, this.note});

  final List<ParsedExercise> items;
  final String? note;

  bool get isEmpty => items.isEmpty;
}
