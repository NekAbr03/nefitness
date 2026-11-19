import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/workout_week_day.dart';
import '../../data/services/ai_food_parser.dart';
import '../../providers/food_providers.dart';
import '../../providers/settings_providers.dart';
import '../../providers/workout_providers.dart';

Future<void> showWeekScheduleSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.92,
      child: const _WeekScheduleSheet(),
    ),
  );
}

class _WeekScheduleSheet extends ConsumerStatefulWidget {
  const _WeekScheduleSheet();

  @override
  ConsumerState<_WeekScheduleSheet> createState() => _WeekScheduleSheetState();
}

class _WeekScheduleSheetState extends ConsumerState<_WeekScheduleSheet> {
  final TextEditingController _constraints = TextEditingController();
  Map<int, int?>? _local;
  String? _error;
  String? _note;
  bool _aiBusy = false;
  bool _saving = false;

  @override
  void dispose() {
    _constraints.dispose();
    super.dispose();
  }

  Map<int, int?> _days(List<WorkoutWeekDay> week) {
    final local = _local;
    if (local != null) return local;
    return {
      for (var weekday = 1; weekday <= 7; weekday++)
        weekday: week
            .where((day) => day.weekday == weekday)
            .map((day) => day.programDay)
            .firstOrNull,
    };
  }

  void _setDay(int weekday, int? programDay) {
    final week = ref.read(workoutWeekProvider).asData?.value ?? const [];
    final next = Map<int, int?>.of(_days(week));
    next[weekday] = programDay;
    setState(() => _local = next);
  }

  Future<void> _renamePrograms(String first, String second) async {
    final firstController = TextEditingController(text: first);
    final secondController = TextEditingController(text: second);

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Названия программ'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: firstController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Программа 1'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: secondController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Программа 2'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );

    if (result != true || !mounted) {
      firstController.dispose();
      secondController.dispose();
      return;
    }

    await ref
        .read(workoutActionsProvider)
        .renameProgram(1, firstController.text);
    await ref
        .read(workoutActionsProvider)
        .renameProgram(2, secondController.text);
    firstController.dispose();
    secondController.dispose();
  }

  Future<void> _askCoach() async {
    final settings = ref.read(settingsControllerProvider).asData?.value;
    final apiKey = ref.read(apiKeyControllerProvider).asData?.value;
    if (settings == null || apiKey == null || apiKey.isEmpty) {
      setState(() => _error = 'Сначала настройте провайдера и ключ.');
      return;
    }

    setState(() {
      _aiBusy = true;
      _error = null;
    });

    try {
      final split = await ref
          .read(aiFoodParserProvider)
          .generateWeekSplit(
            settings: settings,
            apiKey: apiKey,
            constraints: _constraints.text,
          );
      if (!mounted) return;
      setState(() {
        _local = split.days;
        _note = split.note;
        _aiBusy = false;
      });
    } on AiParserException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _aiBusy = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Не удалось получить расписание: $error';
        _aiBusy = false;
      });
    }
  }

  Future<void> _save() async {
    final week = ref.read(workoutWeekProvider).asData?.value ?? const [];
    final days = _days(week);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final now = DateTime.now();

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await ref.read(workoutActionsProvider).saveWeek([
        for (var weekday = 1; weekday <= 7; weekday++)
          WorkoutWeekDay(
            weekday: weekday,
            programDay: days[weekday],
            note: _note,
            updatedAt: now,
          ),
      ]);
      navigator.pop();
      messenger.showSnackBar(
        const SnackBar(content: Text('Расписание недели сохранено')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Не удалось сохранить: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final weekAsync = ref.watch(workoutWeekProvider);
    final week = weekAsync.asData?.value ?? const <WorkoutWeekDay>[];
    final days = _days(week);
    final names =
        ref.watch(workoutProgramsProvider).asData?.value ??
        const <int, String>{};
    final firstName = names[1] ?? 'Программа 1';
    final secondName = names[2] ?? 'Программа 2';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Расписание недели',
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
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              Text(
                'Каждый день недели ссылается на программу «День 1» или '
                '«День 2». Остальные дни — отдых. Экран тренировок открывается '
                'на сегодняшнем дне.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              for (var weekday = 1; weekday <= 7; weekday++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 44,
                        child: Text(
                          WorkoutWeekDay.shortLabels[weekday - 1],
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Expanded(
                        child: DropdownButtonFormField<int?>(
                          initialValue: days[weekday],
                          isDense: true,
                          items: [
                            const DropdownMenuItem<int?>(
                              value: null,
                              child: Text('Отдых'),
                            ),
                            DropdownMenuItem<int?>(
                              value: 1,
                              child: Text(
                                firstName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            DropdownMenuItem<int?>(
                              value: 2,
                              child: Text(
                                secondName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                          onChanged: (value) => _setDay(weekday, value),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _renamePrograms(firstName, secondName),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Переименовать программы'),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _constraints,
                decoration: const InputDecoration(
                  labelText: 'Пожелания тренеру (необязательно)',
                  hintText: '3 тренировки, беречь колено, больше отдыха',
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _aiBusy ? null : _askCoach,
                icon: _aiBusy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_awesome, size: 18),
                label: Text(
                  _aiBusy ? 'Тренер распределяет…' : 'Предложить распределение',
                ),
              ),
              if (_note != null && _note!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  _note!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: theme.colorScheme.onErrorContainer,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Сохраняем…' : 'Сохранить расписание'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
