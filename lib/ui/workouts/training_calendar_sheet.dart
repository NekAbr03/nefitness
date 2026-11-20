import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/calendar_providers.dart';
import '../../providers/settings_providers.dart';
import '../settings/calendar_settings_screen.dart';

/// Быстрое создание события «Тренировка» в Android-календаре.
Future<void> showTrainingCalendarSheet(
  BuildContext context, {
  required String programName,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _TrainingCalendarSheet(programName: programName),
  );
}

class _TrainingCalendarSheet extends ConsumerStatefulWidget {
  const _TrainingCalendarSheet({required this.programName});

  final String programName;

  @override
  ConsumerState<_TrainingCalendarSheet> createState() =>
      _TrainingCalendarSheetState();
}

class _TrainingCalendarSheetState
    extends ConsumerState<_TrainingCalendarSheet> {
  late DateTime _date;
  late TimeOfDay _time;
  int _duration = 45;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _date = now.hour >= 21
        ? DateTime(now.year, now.month, now.day + 1)
        : DateTime(now.year, now.month, now.day);
    _time = const TimeOfDay(hour: 19, minute: 0);
  }

  DateTime get _start =>
      DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute);

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year, now.month, now.day + 60),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null) setState(() => _time = picked);
  }

  Future<void> _save() async {
    if (!_start.isAfter(DateTime.now())) {
      setState(() => _error = 'Это время уже прошло — выберите другое');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(calendarActionsProvider)
          .addEvent(
            start: _start,
            durationMinutes: _duration,
            title: 'Тренировка: ${widget.programName}',
            description: 'neFitness · ${widget.programName}',
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      messenger.showSnackBar(
        const SnackBar(content: Text('Тренировка добавлена в календарь')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '$error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = ref.watch(settingsControllerProvider).asData?.value;
    final calendarReady = settings?.calendarEnabled ?? false;
    final reminderMinutes = settings?.trainingReminderMinutes ?? 60;
    final remindersOn = settings?.trainingRemindersEnabled ?? false;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + keyboard),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Тренировка в календарь',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.programName,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              if (!calendarReady)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Сначала подключите календарь',
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Без доступа к календарю событие создать нельзя.',
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                          fontSize: 12,
                        ),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const CalendarSettingsScreen(),
                          ),
                        ),
                        child: const Text('Открыть настройки'),
                      ),
                    ],
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: _PickTile(
                      icon: Icons.event_outlined,
                      label: 'Дата',
                      value: _formatDate(_date),
                      onTap: _pickDate,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _PickTile(
                      icon: Icons.schedule,
                      label: 'Время',
                      value: _formatTime(_time),
                      onTap: _pickTime,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: _duration,
                decoration: const InputDecoration(labelText: 'Длительность'),
                items: const [
                  DropdownMenuItem(value: 30, child: Text('30 минут')),
                  DropdownMenuItem(value: 45, child: Text('45 минут')),
                  DropdownMenuItem(value: 60, child: Text('1 час')),
                  DropdownMenuItem(value: 90, child: Text('1,5 часа')),
                ],
                onChanged: _busy
                    ? null
                    : (value) {
                        if (value != null) setState(() => _duration = value);
                      },
              ),
              const SizedBox(height: 10),
              Text(
                remindersOn
                    ? 'Напомню за $reminderMinutes мин до начала '
                          '(календарь + уведомление)'
                    : 'Напоминания выключены — событие добавится без сигнала',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _busy || !calendarReady ? null : _save,
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.event_available, size: 20),
                label: Text(_busy ? 'Добавляем…' : 'Добавить в календарь'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime value) {
    const months = [
      'янв',
      'фев',
      'мар',
      'апр',
      'мая',
      'июн',
      'июл',
      'авг',
      'сен',
      'окт',
      'ноя',
      'дек',
    ];
    return '${value.day} ${months[value.month - 1]}';
  }

  String _formatTime(TimeOfDay value) =>
      '${value.hour.toString().padLeft(2, '0')}:'
      '${value.minute.toString().padLeft(2, '0')}';
}

class _PickTile extends StatelessWidget {
  const _PickTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(labelText: label),
        child: Row(
          children: [
            Icon(icon, size: 18, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                value,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
