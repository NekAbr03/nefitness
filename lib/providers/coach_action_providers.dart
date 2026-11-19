import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/day_key.dart';
import '../data/models/coach_action.dart';
import '../data/models/enums.dart';
import '../data/models/measurement.dart';
import '../data/models/parsed_workout_plan.dart';
import 'app_providers.dart';
import 'chat_providers.dart';
import 'dashboard_providers.dart';
import 'workout_providers.dart';

/// Применение действий, которые предложил тренер в чате.
final coachActionsProvider = Provider<CoachActions>(CoachActions.new);

class CoachActions {
  CoachActions(this._ref);

  final Ref _ref;

  Future<String> apply(CoachAction action, {int? messageId}) async {
    final description = await _apply(action);
    if (messageId != null) {
      await _ref.read(chatControllerProvider.notifier).markApplied(messageId);
    }
    return description;
  }

  Future<String> _apply(CoachAction action) async {
    switch (action.type) {
      case 'set_weight':
        return _setWeight(action);
      case 'update_week':
        return _updateWeek(action);
      case 'update_program':
        return _updateProgram(action);
      case 'update_today':
        return _updateToday(action);
      case 'set_workout_note':
        return _setWorkoutNote(action);
      default:
        throw StateError('Неизвестное действие: ${action.type}');
    }
  }

  Future<String> _setWeight(CoachAction action) async {
    final weight = _toDouble(action.data['weight_kg']);
    if (weight == null || weight < 20 || weight > 350) {
      throw StateError('Некорректный вес в действии тренера');
    }
    final fat = _toDouble(action.data['body_fat_pct']);
    final database = _ref.read(appDatabaseProvider);
    await database.measurements.insert(
      Measurement.at(
        measuredAt: DateTime.now(),
        weightKg: weight,
        bodyFatPct: fat != null && fat > 0 && fat < 70 ? fat : null,
        source: MeasurementSource.coach,
      ),
    );
    _ref.invalidate(dashboardProvider);
    _ref.invalidate(measurementsProvider);
    return 'Вес ${weight.toStringAsFixed(1)} кг записан';
  }

  Future<String> _updateWeek(CoachAction action) async {
    final rawDays = action.data['days'];
    if (rawDays is! Map) throw StateError('В действии нет дней недели');

    final days = <int, int?>{};
    for (var weekday = 1; weekday <= 7; weekday++) {
      final value = rawDays['$weekday'] ?? rawDays[weekday];
      final parsed = _toInt(value);
      days[weekday] = (parsed == 1 || parsed == 2) ? parsed : null;
    }
    if (days.values.whereType<int>().isEmpty) {
      throw StateError('Тренер не назначил тренировки');
    }

    await _ref
        .read(workoutActionsProvider)
        .applyWeekSplit(
          ParsedWeekSplit(days: days, note: action.data['note']?.toString()),
        );
    return 'Расписание недели обновлено';
  }

  Future<String> _updateProgram(CoachAction action) async {
    final parsedProgram = _toInt(action.data['program']);
    final program = parsedProgram == 2 ? 2 : 1;
    final items = _parseItems(action.data['items']);
    if (items.isEmpty) throw StateError('В плане нет упражнений');

    await _ref
        .read(workoutActionsProvider)
        .replaceWithParsed(program, ParsedWorkoutPlan(items: items));
    return 'Программа обновлена (${items.length} упр.)';
  }

  Future<String> _updateToday(CoachAction action) async {
    final program = _toInt(action.data['program']) ?? 1;
    final items = _parseItems(action.data['items']);
    if (items.isEmpty) throw StateError('В корректировке нет упражнений');

    final date = action.data['date']?.toString();
    final day = date == null || date.isEmpty ? todayKey() : date;

    await _ref
        .read(appDatabaseProvider)
        .workoutPlans
        .saveOverride(day, program, items);
    _ref.invalidate(todayOverrideProvider);
    _ref.invalidate(selectedWorkoutProvider);
    return 'Тренировка на сегодня скорректирована';
  }

  List<ParsedExercise> _parseItems(Object? value) {
    if (value is! List) return const [];
    final items = <ParsedExercise>[];
    for (final raw in value) {
      if (raw is Map<String, dynamic>) {
        items.add(ParsedExercise.fromJson(raw));
      } else if (raw is Map) {
        items.add(ParsedExercise.fromJson(raw.cast<String, dynamic>()));
      }
    }
    return items;
  }

  double? _toDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.replaceAll(',', '.'));
    return null;
  }

  int? _toInt(Object? value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  Future<String> _setWorkoutNote(CoachAction action) async {
    final text = action.data['text']?.toString().trim();
    if (text == null || text.isEmpty) {
      throw StateError('Пустая рекомендация тренера');
    }
    final date = action.data['date']?.toString();
    final day = date == null || date.isEmpty ? todayKey() : date;

    await _ref.read(appDatabaseProvider).workoutPlans.saveCoachNote(day, text);
    _ref.invalidate(todayCoachNoteProvider);
    return 'Рекомендация добавлена к тренировке';
  }
}
