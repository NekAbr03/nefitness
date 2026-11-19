import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'parsed_workout_plan.dart';

/// Корректировка тренировки на конкретную дату (например, «сегодня» от тренера).
@immutable
class WorkoutDayOverride {
  const WorkoutDayOverride({
    required this.date,
    required this.programId,
    required this.items,
    required this.updatedAt,
  });

  final String date;
  final int programId;
  final List<ParsedExercise> items;
  final DateTime updatedAt;

  Map<String, Object?> toMap() => {
    'date': date,
    'program_id': programId,
    'items_json': jsonEncode(items.map((item) => item.toJson()).toList()),
    'updated_at': updatedAt.millisecondsSinceEpoch,
  };

  factory WorkoutDayOverride.fromMap(Map<String, Object?> map) {
    final rawItems = map['items_json'];
    final items = <ParsedExercise>[];
    if (rawItems is String && rawItems.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawItems);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              items.add(ParsedExercise.fromJson(item));
            } else if (item is Map) {
              items.add(ParsedExercise.fromJson(item.cast<String, dynamic>()));
            }
          }
        }
      } catch (_) {
        // Повреждённый JSON — считаем корректировку пустой.
      }
    }
    return WorkoutDayOverride(
      date: map['date'] as String? ?? '',
      programId: (map['program_id'] as num?)?.toInt() ?? 1,
      items: items,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['updated_at'] as num?)?.toInt() ?? 0,
      ),
    );
  }
}
