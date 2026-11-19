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

  String get targetLabel {
    if (kind == ExerciseKind.warmup) {
      final minutes = ((seconds ?? 300) / 60).ceil();
      return 'разминка · $minutes мин';
    }
    if (kind == ExerciseKind.hold) return '$sets × ${seconds ?? 30} с';
    return '$sets × ${reps ?? 10}';
  }

  Map<String, Object?> toJson() => {
    'name': name,
    'instructions': instructions,
    'kind': kind.code,
    'sets': sets,
    'reps': reps,
    'seconds': seconds,
    'rest_seconds': restSeconds,
  };

  factory ParsedExercise.fromJson(Map<String, dynamic> json) {
    final kindCode = json['kind']?.toString();
    final kind = switch (kindCode) {
      'hold' => ExerciseKind.hold,
      'warmup' => ExerciseKind.warmup,
      _ => ExerciseKind.reps,
    };
    int intOr(Object? value, int fallback) {
      if (value is num) return value.toInt();
      if (value is String) return int.tryParse(value) ?? fallback;
      return fallback;
    }

    final sets = intOr(json['sets'], 3).clamp(1, 10);
    final reps = intOr(json['reps'], 10).clamp(1, 100);
    final seconds = intOr(json['seconds'], 30).clamp(5, 300);
    final rest = intOr(json['rest_seconds'], 90).clamp(15, 300);

    return ParsedExercise(
      name: (json['name'] as String?)?.trim() ?? 'Упражнение',
      instructions:
          (json['instructions'] as String?)?.trim() ??
          'Выполняйте в спокойном темпе, следите за техникой.',
      kind: kind,
      sets: sets,
      reps: kind == ExerciseKind.reps ? reps : null,
      seconds: kind == ExerciseKind.reps ? null : seconds,
      restSeconds: rest,
    );
  }
}

/// Готовый план от тренера до сохранения в базу.
@immutable
class ParsedWorkoutPlan {
  const ParsedWorkoutPlan({required this.items, this.note});

  final List<ParsedExercise> items;
  final String? note;

  bool get isEmpty => items.isEmpty;
}

/// Распределение тренировок по дням недели от тренера.
@immutable
class ParsedWeekSplit {
  const ParsedWeekSplit({required this.days, this.note});

  /// 1 — понедельник … 7 — воскресенье. null — отдых.
  final Map<int, int?> days;
  final String? note;

  int get trainingDays => days.values.whereType<int>().length;

  bool get isEmpty => days.isEmpty;
}
