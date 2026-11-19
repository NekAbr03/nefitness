import 'package:flutter/foundation.dart';

import 'enums.dart';
import 'map_codec.dart';

/// Упражнение из библиотеки: инструкция, тип и параметры по умолчанию.
@immutable
class Exercise {
  const Exercise({
    required this.key,
    required this.name,
    required this.description,
    required this.kind,
    this.sets = 3,
    this.targetReps,
    this.targetSeconds,
    this.restSeconds = 90,
    this.muscleGroup,
    this.equipment,
    this.isCustom = false,
    required this.updatedAt,
  });

  final String key;
  final String name;
  final String description;
  final ExerciseKind kind;
  final int sets;
  final int? targetReps;
  final int? targetSeconds;
  final int restSeconds;
  final String? muscleGroup;
  final String? equipment;
  final bool isCustom;
  final DateTime updatedAt;

  Exercise copyWith({
    String? key,
    String? name,
    String? description,
    ExerciseKind? kind,
    int? sets,
    int? targetReps,
    int? targetSeconds,
    int? restSeconds,
    String? muscleGroup,
    String? equipment,
    bool? isCustom,
    DateTime? updatedAt,
  }) {
    return Exercise(
      key: key ?? this.key,
      name: name ?? this.name,
      description: description ?? this.description,
      kind: kind ?? this.kind,
      sets: sets ?? this.sets,
      targetReps: targetReps ?? this.targetReps,
      targetSeconds: targetSeconds ?? this.targetSeconds,
      restSeconds: restSeconds ?? this.restSeconds,
      muscleGroup: muscleGroup ?? this.muscleGroup,
      equipment: equipment ?? this.equipment,
      isCustom: isCustom ?? this.isCustom,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() => {
    'key': key,
    'name': name,
    'description': description,
    'kind': kind.code,
    'sets': sets,
    'target_reps': targetReps,
    'target_seconds': targetSeconds,
    'rest_seconds': restSeconds,
    'muscle_group': muscleGroup,
    'equipment': equipment,
    'is_custom': boolToInt(isCustom),
    'updated_at': dateToMs(updatedAt),
  };

  factory Exercise.fromMap(Map<String, Object?> map) => Exercise(
    key: stringOrNull(map['key']) ?? '',
    name: stringOrNull(map['name']) ?? 'Без названия',
    description: stringOrNull(map['description']) ?? '',
    kind: ExerciseKind.fromCode(stringOrNull(map['kind'])),
    sets: intOr(map['sets'], 3),
    targetReps: intOrNull(map['target_reps']),
    targetSeconds: intOrNull(map['target_seconds']),
    restSeconds: intOr(map['rest_seconds'], 90),
    muscleGroup: stringOrNull(map['muscle_group']),
    equipment: stringOrNull(map['equipment']),
    isCustom: boolFrom(map['is_custom']),
    updatedAt: dateFrom(map['updated_at']),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Exercise &&
          other.key == key &&
          other.name == name &&
          other.description == description &&
          other.kind == kind &&
          other.sets == sets &&
          other.targetReps == targetReps &&
          other.targetSeconds == targetSeconds &&
          other.restSeconds == restSeconds &&
          other.muscleGroup == muscleGroup &&
          other.equipment == equipment &&
          other.isCustom == isCustom &&
          other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(
    key,
    name,
    description,
    kind,
    sets,
    targetReps,
    targetSeconds,
    restSeconds,
    muscleGroup,
    equipment,
    isCustom,
    updatedAt,
  );
}
