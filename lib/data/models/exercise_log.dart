import 'package:flutter/foundation.dart';

import 'map_codec.dart';

/// Отметка подхода в тренировке: повторы или удержание в секундах.
///
/// [exerciseKey] — стабильный строковый ключ упражнения из программы
/// (`wall_handstand`, `pullups`, `pushups`, `glute_bridge`, `plank`), чтобы
/// история не зависела от порядка в списке.
@immutable
class ExerciseLog {
  const ExerciseLog({
    this.id,
    required this.sessionId,
    required this.exerciseKey,
    this.setIndex = 1,
    this.targetReps,
    this.reps,
    this.holdSeconds,
    this.weightKg,
    this.completed = false,
    required this.createdAt,
  });

  static const Object _unset = Object();

  final int? id;
  final int sessionId;
  final String exerciseKey;

  /// Номер подхода, начиная с 1.
  final int setIndex;

  /// План повторов на подход (для чек-листа).
  final int? targetReps;

  final int? reps;

  /// Фактическое удержание в секундах (стойка, планка).
  final int? holdSeconds;

  /// Дополнительный вес, если упражнение с отягощением.
  final double? weightKg;

  final bool completed;
  final DateTime createdAt;

  ExerciseLog copyWith({
    int? id,
    int? sessionId,
    String? exerciseKey,
    int? setIndex,
    Object? targetReps = _unset,
    Object? reps = _unset,
    Object? holdSeconds = _unset,
    Object? weightKg = _unset,
    bool? completed,
    DateTime? createdAt,
  }) {
    return ExerciseLog(
      id: id ?? this.id,
      sessionId: sessionId ?? this.sessionId,
      exerciseKey: exerciseKey ?? this.exerciseKey,
      setIndex: setIndex ?? this.setIndex,
      targetReps: identical(targetReps, _unset)
          ? this.targetReps
          : asIntOrNull(targetReps),
      reps: identical(reps, _unset) ? this.reps : asIntOrNull(reps),
      holdSeconds: identical(holdSeconds, _unset)
          ? this.holdSeconds
          : asIntOrNull(holdSeconds),
      weightKg: identical(weightKg, _unset)
          ? this.weightKg
          : asDoubleOrNull(weightKg),
      completed: completed ?? this.completed,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap({bool includeId = false}) => {
    if (includeId && id != null) 'id': id,
    'session_id': sessionId,
    'exercise_key': exerciseKey,
    'set_index': setIndex,
    'target_reps': targetReps,
    'reps': reps,
    'hold_seconds': holdSeconds,
    'weight_kg': weightKg,
    'completed': completed ? 1 : 0,
    'created_at': dateToMs(createdAt),
  };

  factory ExerciseLog.fromMap(Map<String, Object?> map) => ExerciseLog(
    id: intOrNull(map['id']),
    sessionId: intOr(map['session_id']),
    exerciseKey: stringOrNull(map['exercise_key']) ?? '',
    setIndex: intOr(map['set_index'], 1),
    targetReps: intOrNull(map['target_reps']),
    reps: intOrNull(map['reps']),
    holdSeconds: intOrNull(map['hold_seconds']),
    weightKg: doubleOrNull(map['weight_kg']),
    completed: boolFrom(map['completed']),
    createdAt: dateFrom(map['created_at']),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExerciseLog &&
          other.id == id &&
          other.sessionId == sessionId &&
          other.exerciseKey == exerciseKey &&
          other.setIndex == setIndex &&
          other.targetReps == targetReps &&
          other.reps == reps &&
          other.holdSeconds == holdSeconds &&
          other.weightKg == weightKg &&
          other.completed == completed &&
          other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(
    id,
    sessionId,
    exerciseKey,
    setIndex,
    targetReps,
    reps,
    holdSeconds,
    weightKg,
    completed,
    createdAt,
  );
}
