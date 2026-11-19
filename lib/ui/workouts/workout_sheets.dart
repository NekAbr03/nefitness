import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/enums.dart';
import '../../data/models/exercise.dart';
import '../../data/models/workout_plan_item.dart';
import '../../providers/workout_providers.dart';

Future<Exercise?> showExercisePickerSheet(BuildContext context) {
  return showModalBottomSheet<Exercise>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.85,
      child: const _ExercisePickerSheet(),
    ),
  );
}

class _ExercisePickerSheet extends ConsumerStatefulWidget {
  const _ExercisePickerSheet();

  @override
  ConsumerState<_ExercisePickerSheet> createState() =>
      _ExercisePickerSheetState();
}

class _ExercisePickerSheetState extends ConsumerState<_ExercisePickerSheet> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final catalog = ref.watch(exerciseCatalogProvider);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Добавить упражнение',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Поиск упражнения',
              prefixIcon: Icon(Icons.search, size: 20),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: OutlinedButton.icon(
            onPressed: () async {
              final created = await showExerciseFormSheet(context);
              if (created != null && context.mounted) {
                Navigator.of(context).pop(created);
              }
            },
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Создать своё упражнение'),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: catalog.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, stackTrace) => Center(child: Text('Ошибка: $error')),
            data: (items) {
              final query = _search.text.trim().toLowerCase();
              final visible = query.isEmpty
                  ? items
                  : items
                        .where(
                          (item) =>
                              item.name.toLowerCase().contains(query) ||
                              item.description.toLowerCase().contains(query),
                        )
                        .toList(growable: false);

              if (visible.isEmpty) {
                return const Center(child: Text('Ничего не найдено'));
              }

              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                itemCount: visible.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final exercise = visible[index];
                  return ListTile(
                    leading: Icon(
                      exercise.kind == ExerciseKind.hold
                          ? Icons.timer_outlined
                          : Icons.fitness_center,
                      color: theme.colorScheme.primary,
                    ),
                    title: Text(exercise.name),
                    subtitle: Text(
                      '${exercise.sets} подх. · '
                      '${exercise.kind == ExerciseKind.hold ? '${exercise.targetSeconds ?? 30} с' : '${exercise.targetReps ?? 10} повт.'}'
                      ' · отдых ${exercise.restSeconds} с',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => Navigator.of(context).pop(exercise),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

Future<Exercise?> showExerciseFormSheet(
  BuildContext context, {
  Exercise? exercise,
}) {
  return showModalBottomSheet<Exercise>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _ExerciseFormSheet(exercise: exercise),
    ),
  );
}

class _ExerciseFormSheet extends StatefulWidget {
  const _ExerciseFormSheet({this.exercise});

  final Exercise? exercise;

  @override
  State<_ExerciseFormSheet> createState() => _ExerciseFormSheetState();
}

class _ExerciseFormSheetState extends State<_ExerciseFormSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.exercise?.name ?? '',
  );
  late final TextEditingController _description = TextEditingController(
    text: widget.exercise?.description ?? '',
  );
  late final TextEditingController _sets = TextEditingController(
    text: (widget.exercise?.sets ?? 3).toString(),
  );
  late final TextEditingController _target = TextEditingController(
    text:
        ((widget.exercise?.kind ?? ExerciseKind.reps) == ExerciseKind.hold
                ? widget.exercise?.targetSeconds
                : widget.exercise?.targetReps)
            ?.toString(),
  );
  late final TextEditingController _rest = TextEditingController(
    text: (widget.exercise?.restSeconds ?? 90).toString(),
  );
  late ExerciseKind _kind = widget.exercise?.kind ?? ExerciseKind.reps;
  String? _error;

  @override
  void dispose() {
    for (final controller in [_name, _description, _sets, _target, _rest]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Название не может быть пустым');
      return;
    }
    final sets = int.tryParse(_sets.text.trim());
    if (sets == null || sets < 1 || sets > 10) {
      setState(() => _error = 'Подходов — от 1 до 10');
      return;
    }
    final target = int.tryParse(_target.text.trim());
    if (target == null ||
        target < 1 ||
        target > (_kind == ExerciseKind.hold ? 300 : 100)) {
      setState(
        () => _error = _kind == ExerciseKind.hold
            ? 'Удержание — от 1 до 300 секунд'
            : 'Повторы — от 1 до 100',
      );
      return;
    }
    final rest = int.tryParse(_rest.text.trim());
    if (rest == null || rest < 15 || rest > 300) {
      setState(() => _error = 'Отдых — от 15 до 300 секунд');
      return;
    }

    final existing = widget.exercise;
    final now = DateTime.now();
    Navigator.of(context).pop(
      Exercise(
        key: existing?.key ?? 'custom_${now.microsecondsSinceEpoch}',
        name: name,
        description: _description.text.trim().isEmpty
            ? 'Выполняйте в спокойном темпе, следите за техникой.'
            : _description.text.trim(),
        kind: _kind,
        sets: sets,
        targetReps: _kind == ExerciseKind.reps ? target : null,
        targetSeconds: _kind == ExerciseKind.hold ? target : null,
        restSeconds: rest,
        isCustom: existing?.isCustom ?? true,
        updatedAt: now,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isEdit = widget.exercise != null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: ListView(
        shrinkWrap: true,
        children: [
          Text(
            isEdit ? 'Упражнение' : 'Новое упражнение',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Название'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _description,
            minLines: 3,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Инструкция',
              hintText: 'Техника, дыхание, на что смотреть',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 12),
          SegmentedButton<ExerciseKind>(
            segments: const [
              ButtonSegment(value: ExerciseKind.reps, label: Text('Повторы')),
              ButtonSegment(value: ExerciseKind.hold, label: Text('Удержание')),
            ],
            selected: {_kind},
            showSelectedIcon: false,
            onSelectionChanged: (values) =>
                setState(() => _kind = values.first),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _sets,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Подходы',
                    suffixText: 'шт',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _target,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: _kind == ExerciseKind.hold
                        ? 'Удержание'
                        : 'Повторы',
                    suffixText: _kind == ExerciseKind.hold ? 'с' : 'раз',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _rest,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Отдых',
                    suffixText: 'с',
                  ),
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _save,
            child: Text(isEdit ? 'Сохранить' : 'Создать и добавить'),
          ),
        ],
      ),
    );
  }
}

/// Параметры пункта плана на конкретный день.
Future<({Exercise exercise, WorkoutPlanItem item})?> showPlanItemSheet(
  BuildContext context, {
  required int programDay,
  required Exercise exercise,
  WorkoutPlanEntry? entry,
}) {
  return showModalBottomSheet<({Exercise exercise, WorkoutPlanItem item})>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _PlanItemSheet(
        programDay: programDay,
        exercise: exercise,
        entry: entry,
      ),
    ),
  );
}

class _PlanItemSheet extends StatefulWidget {
  const _PlanItemSheet({
    required this.programDay,
    required this.exercise,
    this.entry,
  });

  final int programDay;
  final Exercise exercise;
  final WorkoutPlanEntry? entry;

  @override
  State<_PlanItemSheet> createState() => _PlanItemSheetState();
}

class _PlanItemSheetState extends State<_PlanItemSheet> {
  late final TextEditingController _sets = TextEditingController(
    text: (widget.entry?.item.sets ?? widget.exercise.sets).toString(),
  );
  late final TextEditingController _target = TextEditingController(
    text:
        ((widget.entry?.item.targetReps ??
                    widget.entry?.item.targetSeconds ??
                    (widget.exercise.kind == ExerciseKind.hold
                        ? widget.exercise.targetSeconds
                        : widget.exercise.targetReps)) ??
                10)
            .toString(),
  );
  late final TextEditingController _rest = TextEditingController(
    text: (widget.entry?.item.restSeconds ?? widget.exercise.restSeconds)
        .toString(),
  );
  late final TextEditingController _note = TextEditingController(
    text: widget.entry?.item.note ?? '',
  );
  String? _error;

  @override
  void dispose() {
    for (final controller in [_sets, _target, _rest, _note]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _save() {
    final sets = int.tryParse(_sets.text.trim());
    final target = int.tryParse(_target.text.trim());
    final rest = int.tryParse(_rest.text.trim());
    if (sets == null || sets < 1 || sets > 10) {
      setState(() => _error = 'Подходов — от 1 до 10');
      return;
    }
    if (target == null || target < 1) {
      setState(() => _error = 'Укажите цель по повторам или секундам');
      return;
    }
    if (rest == null || rest < 15 || rest > 300) {
      setState(() => _error = 'Отдых — от 15 до 300 секунд');
      return;
    }

    final isHold = widget.exercise.kind == ExerciseKind.hold;
    final item = WorkoutPlanItem(
      id: widget.entry?.item.id,
      programDay: widget.programDay,
      exerciseKey: widget.exercise.key,
      position: widget.entry?.item.position ?? 0,
      sets: sets,
      targetReps: isHold ? null : target,
      targetSeconds: isHold ? target : null,
      restSeconds: rest,
      note: _note.text.trim().isEmpty ? null : _note.text.trim(),
    );

    Navigator.of(context).pop((exercise: widget.exercise, item: item));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isHold = widget.exercise.kind == ExerciseKind.hold;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: ListView(
        shrinkWrap: true,
        children: [
          Text(
            widget.exercise.name,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.exercise.description,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _sets,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Подходы',
                    suffixText: 'шт',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _target,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: isHold ? 'Удержание' : 'Повторы',
                    suffixText: isHold ? 'с' : 'раз',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _rest,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Отдых между подходами',
              suffixText: 'с',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            decoration: const InputDecoration(
              labelText: 'Заметка к упражнению (необязательно)',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _save,
            child: Text(widget.entry == null ? 'Добавить в день' : 'Сохранить'),
          ),
        ],
      ),
    );
  }
}
