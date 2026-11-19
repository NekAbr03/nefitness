import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/parsed_workout_plan.dart';
import '../../data/services/ai_food_parser.dart';
import '../../providers/food_providers.dart';
import '../../providers/settings_providers.dart';
import '../../providers/workout_providers.dart';

Future<void> showAiPlanSheet(BuildContext context, {required int programDay}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.9,
      child: _AiPlanSheet(programDay: programDay),
    ),
  );
}

class _AiPlanSheet extends ConsumerStatefulWidget {
  const _AiPlanSheet({required this.programDay});

  final int programDay;

  @override
  ConsumerState<_AiPlanSheet> createState() => _AiPlanSheetState();
}

class _AiPlanSheetState extends ConsumerState<_AiPlanSheet> {
  final TextEditingController _constraints = TextEditingController(
    text:
        'Дома, есть турник и стена. Беречь колено: без прыжков и глубоких '
        'приседаний. Средний уровень подготовки.',
  );
  ParsedWorkoutPlan? _plan;
  String? _error;
  bool _busy = false;
  bool _saving = false;

  @override
  void dispose() {
    _constraints.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final settings = ref.read(settingsControllerProvider).asData?.value;
    final apiKey = ref.read(apiKeyControllerProvider).asData?.value;
    if (settings == null || apiKey == null || apiKey.isEmpty) {
      setState(() => _error = 'Сначала настройте провайдера и ключ.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final plan = await ref
          .read(aiFoodParserProvider)
          .generateWorkoutPlan(
            settings: settings,
            apiKey: apiKey,
            programDay: widget.programDay,
            constraints: _constraints.text,
          );
      if (!mounted) return;
      setState(() {
        _plan = plan;
        _busy = false;
      });
    } on AiParserException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Не удалось получить план: $error';
      });
    }
  }

  Future<void> _apply() async {
    final plan = _plan;
    if (plan == null || plan.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Заменить программу дня?'),
        content: Text(
          'Текущие упражнения дня ${widget.programDay} будут заменены на '
          '${plan.items.length} новых. Историю тренировок это не затронет.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Заменить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    try {
      await ref
          .read(workoutActionsProvider)
          .replaceWithParsed(widget.programDay, plan);
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text('Программа дня обновлена: ${plan.items.length} упр.'),
        ),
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
    final plan = _plan;
    final names =
        ref.watch(workoutProgramsProvider).asData?.value ??
        const <int, String>{};
    final programName = names[widget.programDay] ?? 'программа';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'План с тренером · $programName',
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
                'Опишите условия и ограничения — тренер соберёт программу. '
                'После сохранения её можно свободно править вручную.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _constraints,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: 'Условия и ограничения',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _busy ? null : _generate,
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_awesome, size: 20),
                label: Text(_busy ? 'Составляем…' : 'Составить программу'),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 18,
                        color: theme.colorScheme.onErrorContainer,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error!,
                          style: TextStyle(
                            color: theme.colorScheme.onErrorContainer,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (plan != null) ...[
                const SizedBox(height: 18),
                Text(
                  'Предпросмотр',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                for (final item in plan.items)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  item.name,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                item.targetLabel,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Отдых ${item.restSeconds} с',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            item.instructions,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                if (plan.note != null && plan.note!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    plan.note!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _saving ? null : _apply,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check, size: 20),
                  label: Text(
                    _saving ? 'Сохраняем…' : 'Заменить программу дня',
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
