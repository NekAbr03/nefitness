import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/exercise.dart';
import '../data/models/parsed_workout_plan.dart';
import '../data/models/workout_plan_item.dart';
import 'app_providers.dart';

/// Выбранный день программы (1 или 2).
final selectedProgramDayProvider =
    NotifierProvider<SelectedProgramDayController, int>(
      SelectedProgramDayController.new,
    );

class SelectedProgramDayController extends Notifier<int> {
  @override
  int build() => 1;

  void select(int day) => state = day.clamp(1, 2);
}

final workoutPlanProvider = FutureProvider.family<List<WorkoutPlanEntry>, int>((
  ref,
  programDay,
) {
  return ref.watch(appDatabaseProvider).workoutPlans.entriesForDay(programDay);
});

final exerciseCatalogProvider = FutureProvider<List<Exercise>>((ref) {
  return ref.watch(appDatabaseProvider).workoutPlans.catalog();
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

  Future<List<WorkoutPlanEntry>> _entries(int programDay) {
    return _ref
        .read(appDatabaseProvider)
        .workoutPlans
        .entriesForDay(programDay);
  }

  void refresh(int programDay) {
    _ref.invalidate(workoutPlanProvider(programDay));
    _ref.invalidate(exerciseCatalogProvider);
  }
}
