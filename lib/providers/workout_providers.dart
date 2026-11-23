import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/day_key.dart';
import '../data/models/exercise.dart';
import '../data/models/parsed_workout_plan.dart';
import '../data/models/workout_day_override.dart';
import '../data/models/workout_plan_item.dart';
import '../data/models/workout_week_day.dart';
import 'app_providers.dart';
import 'widget_providers.dart';

/// Расписание недели: какой шаблон тренировки стоит на каждом дне.
final workoutWeekProvider = FutureProvider<List<WorkoutWeekDay>>((ref) {
  return ref.watch(appDatabaseProvider).workoutPlans.week();
});

final workoutPlanProvider = FutureProvider.family<List<WorkoutPlanEntry>, int>((
  ref,
  programDay,
) {
  return ref.watch(appDatabaseProvider).workoutPlans.entriesForDay(programDay);
});

/// Названия программ (1/2), редактируются пользователем.
final workoutProgramsProvider = FutureProvider<Map<int, String>>((ref) {
  return ref.watch(appDatabaseProvider).workoutPlans.programNames();
});

final exerciseCatalogProvider = FutureProvider<List<Exercise>>((ref) {
  return ref.watch(appDatabaseProvider).workoutPlans.catalog();
});

/// Итог для экрана: статус выбранного дня и его упражнения.
class SelectedWorkout {
  const SelectedWorkout({
    required this.day,
    required this.programDay,
    required this.programName,
    required this.entries,
    this.overrideApplied = false,
  });

  final WorkoutWeekDay? day;
  final int? programDay;
  final String? programName;
  final List<WorkoutPlanEntry> entries;

  /// Тренер скорректировал именно сегодняшнюю тренировку.
  final bool overrideApplied;

  bool get isRest => programDay == null;
}

/// Заметка тренера к выбранному дню.
final selectedCoachNoteProvider = FutureProvider<String?>((ref) {
  final day = ref.watch(selectedDayProvider);
  return ref.watch(appDatabaseProvider).workoutPlans.coachNoteFor(day);
});

/// Корректировка тренировки на выбранный день, если тренер её предложил.
final selectedOverrideProvider = FutureProvider<WorkoutDayOverride?>((ref) {
  final day = ref.watch(selectedDayProvider);
  return ref.watch(appDatabaseProvider).workoutPlans.overrideFor(day);
});

List<WorkoutPlanEntry> _entriesFromOverride(WorkoutDayOverride override) {
  final now = DateTime.now();
  final entries = <WorkoutPlanEntry>[];
  for (var index = 0; index < override.items.length; index++) {
    final parsed = override.items[index];
    final key = 'ov_${override.date}_$index';
    final exercise = Exercise(
      key: key,
      name: parsed.name,
      description: parsed.instructions,
      kind: parsed.kind,
      sets: parsed.sets,
      targetReps: parsed.reps,
      targetSeconds: parsed.seconds,
      restSeconds: parsed.restSeconds,
      isCustom: true,
      updatedAt: now,
    );
    entries.add(
      WorkoutPlanEntry(
        item: WorkoutPlanItem(
          programDay: override.programId,
          exerciseKey: key,
          position: index,
          sets: parsed.sets,
          targetReps: parsed.reps,
          targetSeconds: parsed.seconds,
          restSeconds: parsed.restSeconds,
        ),
        exercise: exercise,
      ),
    );
  }
  return entries;
}

final selectedWorkoutProvider = FutureProvider<SelectedWorkout>((ref) async {
  final weekday = dayStart(ref.watch(selectedDayProvider)).weekday;
  final week = await ref.watch(workoutWeekProvider.future);
  final day = week.firstWhereOrNull((value) => value.weekday == weekday);
  final programDay = day?.programDay;

  final entries = programDay == null
      ? const <WorkoutPlanEntry>[]
      : await ref.watch(workoutPlanProvider(programDay).future);

  final names = await ref.watch(workoutProgramsProvider.future);

  final override = await ref.watch(selectedOverrideProvider.future);
  if (override != null && override.items.isNotEmpty) {
    return SelectedWorkout(
      day: day,
      programDay: override.programId,
      programName: names[override.programId],
      entries: _entriesFromOverride(override),
      overrideApplied: true,
    );
  }

  return SelectedWorkout(
    day: day,
    programDay: programDay,
    programName: names[programDay],
    entries: entries,
  );
});

final selectedWorkoutCompletionProvider = FutureProvider<bool>((ref) async {
  final day = ref.watch(selectedDayProvider);
  final selected = await ref.watch(selectedWorkoutProvider.future);
  final programDay = selected.programDay;
  if (programDay == null) return false;
  return ref.watch(appDatabaseProvider).workouts.isCompleted(day, programDay);
});

/// Выполнение тренировок за неделю: ключ — дата, значение — выполнено.
final weekWorkoutCompletionProvider =
    FutureProvider.family<Map<String, bool>, String>((ref, weekStart) async {
      final database = ref.watch(appDatabaseProvider);
      final week = await ref.watch(workoutWeekProvider.future);
      final programByWeekday = {
        for (final day in week) day.weekday: day.programDay,
      };
      final start = dayStart(weekStart);
      final end = start.add(const Duration(days: 6));
      final from = dayKey(start);
      final to = dayKey(end);
      final completed = await database.workouts.completedSessionKeys(from, to);
      final overrides = await database.workoutPlans.overridesBetween(from, to);
      final result = <String, bool>{};
      for (var index = 0; index < 7; index++) {
        final date = start.add(Duration(days: index));
        final key = dayKey(date);
        final override = overrides[key];
        final programDay = override != null && override.items.isNotEmpty
            ? override.programId
            : programByWeekday[date.weekday];
        if (programDay == null) continue;
        result[key] = completed.contains('$key|$programDay');
      }
      return result;
    });

/// Состояние выбранного дня: отметка выполнения и тренировки из Health Connect.
class SelectedWorkoutState {
  const SelectedWorkoutState({
    required this.day,
    required this.isToday,
    required this.programDay,
    required this.completed,
    required this.healthWorkouts,
    required this.healthMinutes,
    required this.healthSynced,
  });

  final String day;
  final bool isToday;
  final int? programDay;
  final bool completed;
  final int healthWorkouts;
  final int healthMinutes;
  final bool healthSynced;
}

final selectedWorkoutStateProvider = FutureProvider<SelectedWorkoutState>((
  ref,
) async {
  final day = ref.watch(selectedDayProvider);
  final selected = await ref.watch(selectedWorkoutProvider.future);
  final programDay = selected.programDay;
  final completed = programDay == null
      ? false
      : await ref.watch(selectedWorkoutCompletionProvider.future);
  final health = await ref.watch(appDatabaseProvider).health.forDay(day);

  return SelectedWorkoutState(
    day: day,
    isToday: day == todayKey(),
    programDay: programDay,
    completed: completed,
    healthWorkouts: health?.workoutCount ?? 0,
    healthMinutes: health?.workoutMinutes ?? 0,
    healthSynced: health != null,
  );
});

final workoutActionsProvider = Provider<WorkoutActions>(WorkoutActions.new);

class WorkoutActions {
  WorkoutActions(this._ref);

  final Ref _ref;

  Future<void> saveDay(int programDay, List<WorkoutPlanItem> items) async {
    await _ref
        .read(appDatabaseProvider)
        .workoutPlans
        .replaceDay(programDay, items);
    await _ref.read(appDatabaseProvider).workoutPlans.pruneOrphanExercises();
    refresh(programDay);
    _ref.invalidate(exerciseCatalogProvider);
  }

  Future<void> saveExercise(Exercise exercise) async {
    await _ref.read(appDatabaseProvider).workoutPlans.saveExercise(exercise);
    _ref.invalidate(exerciseCatalogProvider);
  }

  Future<void> addExercise(
    int programDay,
    Exercise exercise, {
    int? sets,
    int? reps,
    int? seconds,
    int? restSeconds,
  }) async {
    final entries = await _entries(programDay);
    await saveExercise(exercise);
    final item = WorkoutPlanItem(
      programDay: programDay,
      exerciseKey: exercise.key,
      position: entries.length,
      sets: sets ?? exercise.sets,
      targetReps: reps ?? exercise.targetReps,
      targetSeconds: seconds ?? exercise.targetSeconds,
      restSeconds: restSeconds ?? exercise.restSeconds,
    );
    await _ref.read(appDatabaseProvider).workoutPlans.replaceDay(programDay, [
      ...entries.map((entry) => entry.item),
      item,
    ]);
    refresh(programDay);
  }

  Future<void> removeAt(int programDay, int index) async {
    final entries = await _entries(programDay);
    if (index < 0 || index >= entries.length) return;
    final items = entries.map((entry) => entry.item).toList()..removeAt(index);
    await saveDay(programDay, items);
  }

  Future<void> move(int programDay, int index, int delta) async {
    final entries = await _entries(programDay);
    final target = index + delta;
    if (index < 0 || index >= entries.length) return;
    if (target < 0 || target >= entries.length) return;
    final items = entries.map((entry) => entry.item).toList();
    final moved = items.removeAt(index);
    items.insert(target, moved);
    await saveDay(programDay, items);
  }

  Future<void> updateEntry(
    int programDay,
    WorkoutPlanEntry entry, {
    required Exercise exercise,
    required WorkoutPlanItem item,
  }) async {
    await saveExercise(exercise);
    final entries = await _entries(programDay);
    final items = entries
        .map((current) {
          if (current.item.exerciseKey == entry.item.exerciseKey) return item;
          return current.item;
        })
        .toList(growable: false);
    await saveDay(programDay, items);
  }

  /// Заменяет программу дня планом, который предложил тренер.
  Future<void> replaceWithParsed(int programDay, ParsedWorkoutPlan plan) async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final items = <WorkoutPlanItem>[];
    for (var index = 0; index < plan.items.length; index++) {
      final parsed = plan.items[index];
      final exercise = Exercise(
        key: 'ai_${stamp}_$index',
        name: parsed.name,
        description: parsed.instructions,
        kind: parsed.kind,
        sets: parsed.sets,
        targetReps: parsed.reps,
        targetSeconds: parsed.seconds,
        restSeconds: parsed.restSeconds,
        isCustom: true,
        updatedAt: DateTime.now(),
      );
      await saveExercise(exercise);
      items.add(
        WorkoutPlanItem(
          programDay: programDay,
          exerciseKey: exercise.key,
          position: index,
          sets: parsed.sets,
          targetReps: parsed.reps,
          targetSeconds: parsed.seconds,
          restSeconds: parsed.restSeconds,
        ),
      );
    }
    await saveDay(programDay, items);
  }

  Future<void> saveWeek(Iterable<WorkoutWeekDay> days) async {
    await _ref.read(appDatabaseProvider).workoutPlans.saveWeek(days);
    _ref.invalidate(workoutWeekProvider);
    _refreshWidget();
  }

  Future<void> applyWeekSplit(ParsedWeekSplit split) async {
    final now = DateTime.now();
    await saveWeek([
      for (var weekday = 1; weekday <= 7; weekday++)
        WorkoutWeekDay(
          weekday: weekday,
          programDay: split.days[weekday],
          note: split.note,
          updatedAt: now,
        ),
    ]);
  }

  Future<List<WorkoutPlanEntry>> _entries(int programDay) {
    return _ref
        .read(appDatabaseProvider)
        .workoutPlans
        .entriesForDay(programDay);
  }

  void refresh(int programDay) {
    _ref.invalidate(workoutPlanProvider(programDay));
    _ref.invalidate(exerciseCatalogProvider);
    _ref.invalidate(selectedWorkoutProvider);
    _ref.invalidate(selectedOverrideProvider);
  }

  Future<void> restoreDefaults() async {
    await _ref.read(appDatabaseProvider).workoutPlans.restoreDefaults();
    _ref.invalidate(exerciseCatalogProvider);
    refresh(1);
    refresh(2);
    _ref.invalidate(workoutWeekProvider);
    _refreshWidget();
  }

  Future<void> renameProgram(int id, String name) async {
    await _ref.read(appDatabaseProvider).workoutPlans.renameProgram(id, name);
    _ref.invalidate(workoutProgramsProvider);
    _ref.invalidate(selectedWorkoutProvider);
    _ref.invalidate(selectedOverrideProvider);
    _refreshWidget();
  }

  void _refreshWidget() {
    unawaited(_ref.read(widgetServiceProvider).update());
  }

  Future<void> setCompleted(
    int programDay, {
    required bool completed,
    String? day,
  }) async {
    await _ref
        .read(appDatabaseProvider)
        .workouts
        .setCompleted(day ?? todayKey(), programDay, completed: completed);
    _ref.invalidate(selectedWorkoutCompletionProvider);
    _ref.invalidate(selectedWorkoutStateProvider);
    _ref.invalidate(weekWorkoutCompletionProvider);
  }
}
