import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/enums.dart';
import '../../data/models/workout_plan_item.dart';
import '../../data/models/workout_week_day.dart';
import '../../core/day_key.dart';
import '../../providers/app_providers.dart';
import '../../providers/schedule_providers.dart';
import '../../providers/workout_providers.dart';
import 'ai_plan_sheet.dart';
import 'week_schedule_sheet.dart';
import 'workout_sheets.dart';
import 'workout_session_screen.dart';
import 'training_calendar_sheet.dart';

/// Программа тренировок по дням недели: инструкции, правка, запуск сессии.
class WorkoutsScreen extends ConsumerWidget {
  const WorkoutsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(selectedDayProvider);
    final selectedDate = dayStart(day);
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);
    final monthEnd = DateTime(now.year, now.month + 1, 0);
    final firstMonday = monthStart.subtract(
      Duration(days: monthStart.weekday - 1),
    );
    final currentMonday = DateTime(
      now.year,
      now.month,
      now.day - now.weekday + 1,
    );
    final weeks = <DateTime>[];
    for (
      var start = firstMonday;
      !start.isAfter(monthEnd);
      start = start.add(const Duration(days: 7))
    ) {
      weeks.add(start);
    }
    final selectedMonday = selectedDate.subtract(
      Duration(days: selectedDate.weekday - 1),
    );
    final weekCompletions = ref
        .watch(weekWorkoutCompletionProvider(dayKey(selectedMonday)))
        .asData
        ?.value;
    final workDay = ref.watch(effectiveWorkDayProvider(day)).asData?.value;
    final workType = workDay?.type;
    final week = ref.watch(workoutWeekProvider).asData?.value ?? const [];
    final selected = ref.watch(selectedWorkoutProvider);
    final programDay = selected.asData?.value.programDay;
    final programNames =
        ref.watch(workoutProgramsProvider).asData?.value ??
        const <int, String>{};
    final selectedState = ref.watch(selectedWorkoutStateProvider).asData?.value;
    final coachNote = ref.watch(selectedCoachNoteProvider).asData?.value;
    final entries = selected.asData?.value.entries ?? const [];
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Тренировки'),
        actions: [
          IconButton(
            tooltip: 'Расписание недели',
            onPressed: () => showWeekScheduleSheet(context),
            icon: const Icon(Icons.calendar_month_outlined),
          ),
          IconButton(
            tooltip: 'Составить план с тренером',
            onPressed: programDay == null
                ? null
                : () => showAiPlanSheet(context, programDay: programDay),
            icon: const Icon(Icons.auto_awesome_outlined),
          ),
          IconButton(
            tooltip: 'Добавить упражнение',
            onPressed: programDay == null
                ? null
                : () => _addExercise(context, ref, programDay),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: Column(
        children: [
          _WeekPicker(
            weeks: weeks,
            current: currentMonday,
            selected: selectedMonday,
            onCurrent: () => ref.read(selectedDayProvider.notifier).goToToday(),
            onSelect: (start) {
              final target = start.add(
                Duration(days: selectedDate.weekday - 1),
              );
              ref.read(selectedDayProvider.notifier).setDay(dayKey(target));
            },
          ),
          _WeekStrip(
            week: week,
            selected: selectedDate,
            completions: weekCompletions,
            onSelect: (date) =>
                ref.read(selectedDayProvider.notifier).setDay(dayKey(date)),
          ),
          if (weekCompletions != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  weekCompletions.isEmpty
                      ? 'На этой неделе отдых'
                      : 'Выполнено '
                            '${weekCompletions.values.where((done) => done).length} '
                            'из ${weekCompletions.length}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          Expanded(
            child: selected.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stackTrace) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Не удалось загрузить тренировку: $error'),
                ),
              ),
              data: (value) {
                if (value.isRest) {
                  return _RestDay(
                    weekday: value.day?.shortLabel ?? '',
                    note: value.day?.note,
                    workDay: workType,
                    workNote: workDay?.note,
                    firstName: programNames[1] ?? 'Программа 1',
                    secondName: programNames[2] ?? 'Программа 2',
                    healthWorkouts: selectedState?.healthWorkouts ?? 0,
                    healthMinutes: selectedState?.healthMinutes ?? 0,
                    onStart: (programDay) =>
                        _startExtra(context, ref, programDay, selectedDay: day),
                    onSchedule: () => showWeekScheduleSheet(context),
                  );
                }

                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 172),
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${value.programName ?? 'Программа'} · ${value.entries.length} упражнений',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (workType != null) _WorkDayChip(type: workType),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Нажмите на карточку, чтобы раскрыть инструкцию',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (value.overrideApplied)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.tertiaryContainer,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.auto_fix_high,
                                size: 18,
                                color: theme.colorScheme.onTertiaryContainer,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Тренер скорректировал тренировку на этот день',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color:
                                        theme.colorScheme.onTertiaryContainer,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () async {
                                  await ref
                                      .read(appDatabaseProvider)
                                      .workoutPlans
                                      .clearOverride(day);
                                  ref.invalidate(selectedOverrideProvider);
                                  ref.invalidate(selectedWorkoutProvider);
                                },
                                child: const Text('Сбросить'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    if (selectedState != null &&
                        value.programDay != null &&
                        !selectedDate.isAfter(dayStart(todayKey()))) ...[
                      _DayStatus(
                        state: selectedState,
                        onToggle: (next) => ref
                            .read(workoutActionsProvider)
                            .setCompleted(
                              value.programDay!,
                              completed: next,
                              day: day,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          onPressed: () => showTrainingCalendarSheet(
                            context,
                            programName:
                                value.programName ??
                                programNames[value.programDay] ??
                                'Тренировка',
                          ),
                          icon: const Icon(
                            Icons.event_available_outlined,
                            size: 18,
                          ),
                          label: const Text('Добавить в календарь'),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (value.entries.isEmpty)
                      _EmptyPlan(
                        onAi: () => showAiPlanSheet(
                          context,
                          programDay: value.programDay!,
                        ),
                        onAdd: () =>
                            _addExercise(context, ref, value.programDay!),
                        onRestore: () =>
                            ref.read(workoutActionsProvider).restoreDefaults(),
                      )
                    else ...[
                      if (coachNote != null && coachNote.trim().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.tips_and_updates_outlined,
                                  size: 18,
                                  color: theme.colorScheme.onPrimaryContainer,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Тренер: $coachNote',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: theme
                                              .colorScheme
                                              .onPrimaryContainer,
                                        ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Убрать рекомендацию',
                                  onPressed: () async {
                                    await ref
                                        .read(appDatabaseProvider)
                                        .workoutPlans
                                        .clearCoachNote(day);
                                    ref.invalidate(selectedCoachNoteProvider);
                                  },
                                  icon: const Icon(Icons.close, size: 18),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (!value.entries.any(
                        (entry) => entry.exercise.kind == ExerciseKind.warmup,
                      ))
                        const _WarmupStrip(),
                      const SizedBox(height: 8),
                      for (var index = 0; index < value.entries.length; index++)
                        Column(
                          children: [
                            _PlanCard(
                              entry: value.entries[index],
                              index: index,
                              total: value.entries.length,
                              onEdit: () => _editEntry(
                                context,
                                ref,
                                value.programDay!,
                                value.entries[index],
                              ),
                              onDelete: () => _deleteEntry(
                                context,
                                ref,
                                value.programDay!,
                                index,
                                value.entries[index],
                              ),
                              onMove: (delta) => ref
                                  .read(workoutActionsProvider)
                                  .move(value.programDay!, index, delta),
                            ),
                            if (index < value.entries.length - 1)
                              _RestMarker(
                                seconds: value.entries[index].item.restSeconds,
                              ),
                          ],
                        ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () =>
                            _addExercise(context, ref, value.programDay!),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Добавить упражнение'),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton:
          (programDay != null &&
              entries.isNotEmpty &&
              selectedState?.isToday == true)
          ? Padding(
              padding: const EdgeInsets.only(bottom: 96),
              child: FloatingActionButton.extended(
                heroTag: 'start-workout',
                onPressed: () => _startWorkout(
                  context,
                  ref,
                  programDay,
                  entries,
                  programNames[programDay],
                  day: day,
                ),
                icon: const Icon(Icons.play_arrow),
                label: const Text('Начать'),
              ),
            )
          : null,
    );
  }

  Future<void> _startExtra(
    BuildContext context,
    WidgetRef ref,
    int programDay, {
    required String selectedDay,
  }) async {
    final entries = await ref
        .read(appDatabaseProvider)
        .workoutPlans
        .entriesForDay(programDay);
    if (!context.mounted) return;
    if (entries.isEmpty) {
      await showAiPlanSheet(context, programDay: programDay);
      return;
    }
    final name = ref.read(workoutProgramsProvider).asData?.value[programDay];
    await _startWorkout(
      context,
      ref,
      programDay,
      entries,
      name,
      day: selectedDay,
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
    WidgetRef ref,
    int programDay,
    List<WorkoutPlanEntry> entries,
    String? programName, {
    required String day,
  }) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => WorkoutSessionScreen(
          programDay: programDay,
          programName: programName,
          entries: entries,
          day: day,
        ),
      ),
    );
    if (context.mounted) {
      // Сессия могла завершиться — обновляем отметку выполнения.
      ref.invalidate(selectedWorkoutStateProvider);
      ref.invalidate(selectedWorkoutCompletionProvider);
      ref.invalidate(weekWorkoutCompletionProvider);
    }
  }
}

class _WeekPicker extends StatelessWidget {
  const _WeekPicker({
    required this.weeks,
    required this.current,
    required this.selected,
    required this.onCurrent,
    required this.onSelect,
  });

  final List<DateTime> weeks;
  final DateTime current;
  final DateTime selected;
  final VoidCallback onCurrent;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final others = weeks
        .where((start) => !_sameDay(start, current))
        .toList(growable: false);
    final chips = <Widget>[];
    for (var index = 0; index < others.length; index++) {
      if (index > 0) chips.add(const SizedBox(width: 8));
      chips.add(
        _WeekChip(
          label: _weekLabel(others[index]),
          selected: _sameDay(selected, others[index]),
          onTap: () => onSelect(others[index]),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Row(
        children: [
          _WeekChip(
            label: 'Сейчас',
            selected: _sameDay(selected, current),
            onTap: onCurrent,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: chips),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekChip extends StatelessWidget {
  const _WeekChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }
}

String _weekLabel(DateTime start) {
  final end = start.add(const Duration(days: 6));
  if (start.month == end.month) {
    return '${start.day}–${end.day}';
  }
  return '${start.day} ${_monthsShort[start.month - 1]} – '
      '${end.day} ${_monthsShort[end.month - 1]}';
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

const List<String> _monthsShort = [
  'янв',
  'фев',
  'мар',
  'апр',
  'май',
  'июн',
  'июл',
  'авг',
  'сен',
  'окт',
  'ноя',
  'дек',
];

class _WeekStrip extends StatelessWidget {
  const _WeekStrip({
    required this.week,
    required this.selected,
    required this.onSelect,
    this.completions,
  });

  final List<WorkoutWeekDay> week;
  final DateTime selected;
  final ValueChanged<DateTime> onSelect;
  final Map<String, bool>? completions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final byWeekday = {for (final day in week) day.weekday: day};
    final monday = DateTime(
      selected.year,
      selected.month,
      selected.day - selected.weekday + 1,
    );
    final cells = <Widget>[];

    for (var index = 0; index < 7; index++) {
      final date = monday.add(Duration(days: index));
      final weekday = date.weekday;
      final isSelected =
          date.year == selected.year &&
          date.month == selected.month &&
          date.day == selected.day;
      final completed = completions?[dayKey(date)] ?? false;

      cells.add(
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => onSelect(date),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: isSelected
                      ? theme.colorScheme.primaryContainer
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    Text(
                      WorkoutWeekDay.shortLabels[weekday - 1],
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isSelected
                            ? theme.colorScheme.onPrimaryContainer
                            : theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${date.day}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: isSelected
                            ? theme.colorScheme.onPrimaryContainer.withValues(
                                alpha: 0.8,
                              )
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 3),
                    if (completed)
                      Icon(
                        Icons.check_circle,
                        size: 11,
                        color: theme.colorScheme.tertiary,
                      )
                    else
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: byWeekday[weekday]?.isRest ?? true
                              ? theme.colorScheme.outlineVariant
                              : theme.colorScheme.primary,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Row(children: cells),
    );
  }
}

class _DayStatus extends StatelessWidget {
  const _DayStatus({required this.state, required this.onToggle});

  final SelectedWorkoutState state;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final completed = state.completed;

    return Card(
      color: completed ? scheme.primaryContainer : scheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  completed ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: completed
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        completed
                            ? 'Тренировка отмечена выполненной'
                            : 'Отметить тренировку выполненной',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: completed
                              ? scheme.onPrimaryContainer
                              : scheme.onSurface,
                        ),
                      ),
                      Text(
                        completed
                            ? 'Можно снять отметку, если передумали'
                            : 'Без прохождения сессии — просто фиксация факта',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: completed
                              ? scheme.onPrimaryContainer.withValues(
                                  alpha: 0.75,
                                )
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch.adaptive(value: completed, onChanged: onToggle),
              ],
            ),
            if (state.healthWorkouts > 0 && !completed)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    Icon(
                      Icons.favorite_outline,
                      size: 16,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Health Connect: ${state.healthWorkouts} тренировок, '
                        '${state.healthMinutes} мин',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => onToggle(true),
                      child: const Text('Засчитать'),
                    ),
                  ],
                ),
              )
            else if (state.healthWorkouts > 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Health Connect: ${state.healthWorkouts} тренировок, '
                  '${state.healthMinutes} мин',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onPrimaryContainer.withValues(alpha: 0.75),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _WorkDayChip extends StatelessWidget {
  const _WorkDayChip({required this.type});

  final WorkDayType type;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isShift = type == WorkDayType.shift;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: isShift
            ? scheme.primaryContainer
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isShift ? Icons.work_outline : Icons.weekend_outlined,
            size: 13,
            color: isShift
                ? scheme.onPrimaryContainer
                : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 4),
          Text(
            type.label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: isShift
                  ? scheme.onPrimaryContainer
                  : scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _RestDay extends StatelessWidget {
  const _RestDay({
    required this.weekday,
    required this.note,
    required this.firstName,
    required this.secondName,
    required this.healthWorkouts,
    required this.healthMinutes,
    required this.onStart,
    required this.onSchedule,
    this.workDay,
    this.workNote,
  });

  final String weekday;
  final String? note;
  final WorkDayType? workDay;
  final String? workNote;
  final String firstName;
  final String secondName;
  final int healthWorkouts;
  final int healthMinutes;
  final ValueChanged<int> onStart;
  final VoidCallback onSchedule;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isWorkDay = workDay == WorkDayType.shift;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 112),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              children: [
                Icon(
                  isWorkDay ? Icons.work_outline : Icons.self_improvement,
                  size: 40,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(height: 10),
                Text(
                  isWorkDay
                      ? '$weekday — рабочий день без тренировок'
                      : '$weekday — день отдыха',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                Text(
                  isWorkDay
                      ? 'По плану сегодня смена без тренировки. Если останутся '
                            'силы — можно сделать короткую сессию.'
                      : 'Восстановление — часть плана. Если чувствуете силы, '
                            'можно потренироваться вне графика.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (workDay != null) ...[
                  const SizedBox(height: 10),
                  _WorkDayChip(type: workDay!),
                ],
                if (workNote != null && workNote!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    workNote!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                if (note != null && note!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    note!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                if (healthWorkouts > 0) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Health Connect: $healthWorkouts тренировок · '
                    '$healthMinutes мин',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonal(
                        onPressed: () => onStart(1),
                        child: Text(
                          firstName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.tonal(
                        onPressed: () => onStart(2),
                        child: Text(
                          secondName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: onSchedule,
                  child: const Text('Изменить расписание недели'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _WarmupStrip extends StatelessWidget {
  const _WarmupStrip();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            Icons.self_improvement,
            size: 18,
            color: scheme.onSecondaryContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Разминка · 5 мин — суставы, запястья, плечи',
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSecondaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RestMarker extends StatelessWidget {
  const _RestMarker({required this.seconds});

  final int seconds;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: Divider(color: theme.colorScheme.outlineVariant)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              'перерыв $seconds с',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(child: Divider(color: theme.colorScheme.outlineVariant)),
        ],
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
  const _EmptyPlan({
    required this.onAi,
    required this.onAdd,
    required this.onRestore,
  });

  final VoidCallback onAi;
  final VoidCallback onAdd;
  final VoidCallback onRestore;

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
            TextButton(
              onPressed: onRestore,
              child: const Text('Вернуть базовую программу'),
            ),
          ],
        ),
      ),
    );
  }
}
