import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/day_key.dart';
import '../../data/models/enums.dart';
import '../../data/models/parsed_schedule.dart';
import '../../data/models/work_schedule_day.dart';
import '../../data/services/ai_food_parser.dart';
import '../../providers/food_providers.dart';
import '../../providers/schedule_providers.dart';
import '../../providers/settings_providers.dart';
import '../common/format.dart';

Future<void> showScheduleImportSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.92,
        child: const ScheduleImportSheet(),
      ),
    ),
  );
}

/// Импорт графика смен со скриншота + ручная правка перед сохранением.
class ScheduleImportSheet extends ConsumerStatefulWidget {
  const ScheduleImportSheet({super.key});

  @override
  ConsumerState<ScheduleImportSheet> createState() =>
      _ScheduleImportSheetState();
}

class _ScheduleImportSheetState extends ConsumerState<ScheduleImportSheet> {
  final TextEditingController _employee = TextEditingController();
  List<ScheduleDraftDay> _drafts = const [];
  String? _note;
  String? _error;
  bool _recognizing = false;
  bool _saving = false;
  bool _emptyIsDayOff = false;

  @override
  void dispose() {
    _employee.dispose();
    super.dispose();
  }

  Future<void> _pickScreenshot() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery);
    if (file == null || !mounted) return;

    final settings = ref.read(settingsControllerProvider).asData?.value;
    final apiKey = ref.read(apiKeyControllerProvider).asData?.value;
    if (settings == null || apiKey == null || apiKey.isEmpty) {
      setState(() {
        _error = 'Сначала укажите провайдера и API-ключ в настройках.';
      });
      return;
    }

    setState(() {
      _recognizing = true;
      _error = null;
    });

    try {
      final bytes =
          await FlutterImageCompress.compressWithFile(
            file.path,
            minWidth: 2200,
            minHeight: 2200,
            quality: 86,
            format: CompressFormat.jpeg,
          ) ??
          await file.readAsBytes();

      final parsed = await ref
          .read(aiFoodParserProvider)
          .parseScheduleScreenshot(
            settings: settings,
            apiKey: apiKey,
            imageBytes: bytes,
            employeeName: _employee.text,
            emptyIsDayOff: _emptyIsDayOff,
          );

      if (!mounted) return;
      setState(() {
        _drafts = _draftsFrom(parsed);
        _note = parsed.note;
        _recognizing = false;
      });
    } on AiParserException catch (error) {
      if (!mounted) return;
      setState(() {
        _recognizing = false;
        _error = error.visionLikelyUnsupported
            ? '${error.message}\nМодель не принимает изображения — выберите '
                  'мультимодальную модель для фото в настройках.'
            : error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _recognizing = false;
        _error = 'Не удалось разобрать скриншот: $error';
      });
    }
  }

  List<ScheduleDraftDay> _draftsFrom(ParsedSchedule parsed) {
    final drafts = <ScheduleDraftDay>[
      for (final date in parsed.shifts)
        ScheduleDraftDay(date: date, type: WorkDayType.shift),
      for (final date in parsed.daysOff)
        ScheduleDraftDay(date: date, type: WorkDayType.dayOff),
    ];
    drafts.sort((a, b) => a.date.compareTo(b.date));
    return drafts;
  }

  Future<void> _addManualDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now.subtract(const Duration(days: 60)),
      lastDate: now.add(const Duration(days: 180)),
    );
    if (picked == null || !mounted) return;

    final key = dayKey(picked);
    if (_drafts.any((draft) => draft.date == key)) {
      setState(() => _error = 'Этот день уже есть в списке');
      return;
    }
    setState(() {
      _drafts = [
        ..._drafts,
        ScheduleDraftDay(date: key, type: WorkDayType.shift),
      ]..sort((a, b) => a.date.compareTo(b.date));
      _error = null;
    });
  }

  void _toggleType(int index) {
    final next = List<ScheduleDraftDay>.of(_drafts);
    final draft = next[index];
    next[index] = draft.copyWith(
      type: draft.type == WorkDayType.shift
          ? WorkDayType.dayOff
          : WorkDayType.shift,
    );
    setState(() => _drafts = next);
  }

  void _remove(int index) {
    final next = List<ScheduleDraftDay>.of(_drafts)..removeAt(index);
    setState(() => _drafts = next);
  }

  Future<void> _save() async {
    if (_drafts.isEmpty) {
      setState(() => _error = 'Нет дней для сохранения');
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final now = DateTime.now();
      await ref
          .read(scheduleActionsProvider)
          .save(
            _drafts.map(
              (draft) => WorkScheduleDay(
                date: draft.date,
                type: draft.type,
                updatedAt: now,
              ),
            ),
          );
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(content: Text('График сохранён: ${_drafts.length} дн.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Не удалось сохранить: $error';
      });
    }
  }

  Future<void> _clearAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Очистить график?'),
        content: const Text('Все отмеченные смены и выходные удалятся.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Очистить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(scheduleActionsProvider).clear();
    if (!mounted) return;
    setState(() => _drafts = const []);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shiftCount = _drafts
        .where((draft) => draft.type == WorkDayType.shift)
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'График смен',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Закрыть',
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
                'Загрузите скриншот графика из мессенджера или таблицы — '
                'модель извлечёт даты, а вы поправите типы дней в один тап.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _employee,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Сотрудник (как в таблице)',
                  hintText: 'Матвей',
                  helperText:
                      'Для общей таблицы обязательно: разбираем строки только '
                      'этого человека',
                ),
              ),
              const SizedBox(height: 4),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _emptyIsDayOff,
                onChanged: (value) => setState(() => _emptyIsDayOff = value),
                title: const Text('Пустая ячейка — выходной'),
                subtitle: const Text(
                  'Включите, если в таблице выходные не помечены буквой «в»',
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed: _recognizing ? null : _pickScreenshot,
                icon: _recognizing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.image_outlined, size: 20),
                label: Text(
                  _recognizing ? 'Распознаём график…' : 'Загрузить скриншот',
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _addManualDay,
                icon: const Icon(Icons.add, size: 20),
                label: const Text('Добавить день вручную'),
              ),
              const SizedBox(height: 6),
              Text(
                'Совет: обрежьте скриншот до строк нужного сотрудника — '
                'мелкие ячейки широкой таблицы читаются точнее.',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                _ErrorBanner(message: _error!),
              ],
              if (_note != null && _note!.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  _note!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              if (_drafts.isEmpty)
                Text(
                  'Пока нет распознанных дней.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              else
                for (var index = 0; index < _drafts.length; index++)
                  _DraftRow(
                    draft: _drafts[index],
                    onToggle: () => _toggleType(index),
                    onRemove: () => _remove(index),
                  ),
              if (_drafts.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Дней: ${_drafts.length} · смен: $shiftCount · '
                  'выходных: ${_drafts.length - shiftCount}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _saving || _drafts.isEmpty ? null : _save,
                child: Text(_saving ? 'Сохраняем…' : 'Сохранить график'),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: _saving ? null : _clearAll,
                child: const Text('Очистить график'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DraftRow extends StatelessWidget {
  const _DraftRow({
    required this.draft,
    required this.onToggle,
    required this.onRemove,
  });

  final ScheduleDraftDay draft;
  final VoidCallback onToggle;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isShift = draft.type == WorkDayType.shift;
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isShift
              ? scheme.primaryContainer.withValues(alpha: 0.55)
              : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${formatShortDay(dayStart(draft.date))} · '
                    '${formatWeekdayShort(dayStart(draft.date))}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    draft.date,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: onToggle,
              icon: Icon(
                isShift ? Icons.work_outline : Icons.weekend_outlined,
                size: 18,
              ),
              label: Text(draft.type.label),
            ),
            IconButton(
              tooltip: 'Удалить день',
              onPressed: onRemove,
              icon: const Icon(Icons.close, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, size: 18, color: scheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: scheme.onErrorContainer, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
