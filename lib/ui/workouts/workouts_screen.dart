import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/workout_plan_item.dart';
import '../../providers/workout_providers.dart';
import 'ai_plan_sheet.dart';
import 'workout_sheets.dart';
import 'workout_session_screen.dart';

/// Программа тренировок: инструкции, редактирование, запуск сессии.
class WorkoutsScreen extends ConsumerWidget {
  const WorkoutsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(selectedProgramDayProvider);
    final plan = ref.watch(workoutPlanProvider(day));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Тренировки'),
        actions: [
          IconButton(
            tooltip: 'Составить план с тренером',
            onPressed: () => showAiPlanSheet(context, programDay: day),
            icon: const Icon(Icons.auto_awesome_outlined),
          ),
          IconButton(
            tooltip: 'Добавить упражнение',
            onPressed: () => _addExercise(context, ref, day),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: plan.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Не удалось загрузить программу: $error'),
          ),
        ),
        data: (entries) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: [
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 1, label: Text('День 1')),
                ButtonSegment(value: 2, label: Text('День 2')),
              ],
              selected: {day},
              showSelectedIcon: false,
              onSelectionChanged: (values) => ref
                  .read(selectedProgramDayProvider.notifier)
                  .select(values.first),
            ),
            const SizedBox(height: 12),
            if (entries.isEmpty)
              _EmptyPlan(
                onAi: () => showAiPlanSheet(context, programDay: day),
                onAdd: () => _addExercise(context, ref, day),
              )
            else ...[
              Text(
                '${entries.length} упражнений · нажмите на карточку, чтобы '
                'прочитать инструкцию',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              for (var index = 0; index < entries.length; index++)
                _PlanCard(
                  entry: entries[index],
                  index: index,
                  total: entries.length,
                  onEdit: () => _editEntry(context, ref, day, entries[index]),
                  onDelete: () =>
                      _deleteEntry(context, ref, day, index, entries[index]),
                  onMove: (delta) =>
                      ref.read(workoutActionsProvider).move(day, index, delta),
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => _addExercise(context, ref, day),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Добавить упражнение'),
              ),
            ],
          ],
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: plan.asData?.value.isNotEmpty ?? false
          ? Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: FloatingActionButton.extended(
                heroTag: 'start-workout',
                onPressed: () =>
                    _startWorkout(context, day, plan.asData!.value),
                icon: const Icon(Icons.play_arrow),
                label: const Text('Начать'),
              ),
            )
          : null,
    );
  }

  Future<void> _addExercise(
    BuildContext context,
    WidgetRef ref,
    int programDay,
  ) async {
    final exercise = await showExercisePickerSheet(context);
    if (exercise == null || !context.mounted) return;

    final result = await showPlanItemSheet(
      context,
      programDay: programDay,
      exercise: exercise,
    );
    if (result == null) return;

    await ref
        .read(workoutActionsProvider)
        .addExercise(
          programDay,
          result.exercise,
          sets: result.item.sets,
          reps: result.item.targetReps,
          seconds: result.item.targetSeconds,
          restSeconds: result.item.restSeconds,
        );
  }

  Future<void> _editEntry(
    BuildContext context,
    WidgetRef ref,
    int programDay,
    WorkoutPlanEntry entry,
  ) async {
    final result = await showPlanItemSheet(
      context,
      programDay: programDay,
      exercise: entry.exercise,
      entry: entry,
    );
    if (result == null) return;

    await ref
        .read(workoutActionsProvider)
        .updateEntry(
          programDay,
          entry,
          exercise: result.exercise,
          item: result.item,
        );
  }

  Future<void> _deleteEntry(
    BuildContext context,
    WidgetRef ref,
    int programDay,
    int index,
    WorkoutPlanEntry entry,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Убрать упражнение?'),
        content: Text('«${entry.exercise.name}» исчезнет из программы дня.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Убрать'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(workoutActionsProvider).removeAt(programDay, index);
  }

  Future<void> _startWorkout(
    BuildContext context,
    int programDay,
    List<WorkoutPlanEntry> entries,
  ) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            WorkoutSessionScreen(programDay: programDay, entries: entries),
      ),
    );
  }
}

class _PlanCard extends StatefulWidget {
  const _PlanCard({
    required this.entry,
    required this.index,
    required this.total,
    required this.onEdit,
    required this.onDelete,
    required this.onMove,
  });

  final WorkoutPlanEntry entry;
  final int index;
  final int total;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<int> onMove;

  @override
  State<_PlanCard> createState() => _PlanCardState();
}

class _PlanCardState extends State<_PlanCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entry = widget.entry;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: Text(
                      '${widget.index + 1}',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.exercise.name,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${entry.targetLabel} · отдых ${entry.item.restSeconds} с',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    _expanded ? Icons.expand_less : Icons.expand_more,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Действия',
                    icon: Icon(
                      Icons.more_vert,
                      size: 20,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    padding: EdgeInsets.zero,
                    onSelected: (value) {
                      switch (value) {
                        case 'edit':
                          widget.onEdit();
                        case 'delete':
                          widget.onDelete();
                        case 'up':
                          widget.onMove(-1);
                        case 'down':
                          widget.onMove(1);
                      }
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: 'edit',
                        child: Text('Изменить параметры'),
                      ),
                      PopupMenuItem(
                        value: 'up',
                        enabled: widget.index > 0,
                        child: const Text('Выше'),
                      ),
                      PopupMenuItem(
                        value: 'down',
                        enabled: widget.index < widget.total - 1,
                        child: const Text('Ниже'),
                      ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Убрать из дня'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Divider(color: theme.colorScheme.outlineVariant),
                  const SizedBox(height: 6),
                  Text(
                    entry.exercise.description,
                    style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
                  ),
                  if (entry.item.note != null &&
                      entry.item.note!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      entry.item.note!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _EmptyPlan extends StatelessWidget {
  const _EmptyPlan({required this.onAi, required this.onAdd});

  final VoidCallback onAi;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            Icon(
              Icons.fitness_center,
              size: 34,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 10),
            Text('Программа дня пуста', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(
              'Соберите план с тренером или добавьте упражнения вручную — '
              'потом всё можно отредактировать.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onAi,
              icon: const Icon(Icons.auto_awesome, size: 18),
              label: const Text('Составить с тренером'),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Добавить вручную'),
            ),
          ],
        ),
      ),
    );
  }
}
