import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/calendar_event.dart';
import '../../providers/calendar_providers.dart';
import '../../providers/settings_providers.dart';
import '../common/format.dart';

/// Настройки Android-календаря и напоминаний о тренировках.
class CalendarSettingsScreen extends ConsumerStatefulWidget {
  const CalendarSettingsScreen({super.key});

  @override
  ConsumerState<CalendarSettingsScreen> createState() =>
      _CalendarSettingsScreenState();
}

class _CalendarSettingsScreenState
    extends ConsumerState<CalendarSettingsScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _enable() async {
    await _run(() async {
      await ref.read(calendarActionsProvider).enable();
    });
  }

  Future<void> _disable() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Отключить календарь?'),
        content: const Text(
          'Тренер перестанет видеть события и не сможет добавлять тренировки '
          'в календарь. Уже созданные события останутся.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Отключить'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _run(() async {
      await ref.read(calendarActionsProvider).disable();
    });
  }

  Future<void> _syncNow() async {
    await _run(() async {
      final count = await ref.read(calendarActionsProvider).syncNow();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count == 0
                ? 'Событий не найдено или нет доступа'
                : 'Загружено событий: $count',
          ),
        ),
      );
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setReminders(bool enabled) async {
    await _run(() async {
      await ref.read(calendarActionsProvider).setTrainingReminders(enabled);
    });
  }

  Future<void> _setReminderMinutes(int minutes) async {
    await _run(() async {
      await ref.read(calendarActionsProvider).setReminderMinutes(minutes);
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    final sources = ref.watch(calendarSourcesProvider);
    final events = ref.watch(calendarEventsProvider).asData?.value ?? const [];
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Календарь')),
      body: settings.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Не удалось загрузить настройки: $error'),
          ),
        ),
        data: (value) {
          final calendars = (sources.asData?.value ?? const <CalendarSource>[])
              .where((source) => source.isWritable)
              .toList();
          final selectedId = value.calendarId;
          final selectedExists = calendars.any(
            (calendar) => calendar.id == selectedId,
          );

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.calendar_month_outlined,
                            color: theme.colorScheme.primary,
                            size: 26,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Календарь для тренера',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Тренер видит ваши встречи и смены и ставит тренировки '
                        'в свободное время. Событие «Тренировка» с напоминанием '
                        'создаётся в выбранном календаре. Доступ не покидает '
                        'телефон: события читаются через системный Android '
                        'Calendar Provider, без Google OAuth.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (!value.calendarEnabled)
                _DisabledCard(busy: _busy, onEnable: _enable)
              else
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.check_circle,
                              color: theme.colorScheme.primary,
                              size: 22,
                            ),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'Календарь подключён',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ),
                            TextButton(
                              onPressed: _busy ? null : _disable,
                              child: const Text('Отключить'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (sources.isLoading)
                          const LinearProgressIndicator()
                        else if (calendars.isEmpty)
                          Text(
                            'Нет календарей для записи. Добавьте аккаунт в '
                            'приложении «Календарь» и обновите список.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.error,
                            ),
                          )
                        else
                          DropdownButtonFormField<String>(
                            initialValue: selectedExists ? selectedId : null,
                            decoration: const InputDecoration(
                              labelText: 'Куда добавлять тренировки',
                            ),
                            items: [
                              for (final calendar in calendars)
                                DropdownMenuItem(
                                  value: calendar.id,
                                  child: Text(
                                    calendar.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: _busy
                                ? null
                                : (id) {
                                    final calendar = calendars
                                        .where((item) => item.id == id)
                                        .firstOrNull;
                                    if (calendar == null) return;
                                    _run(() async {
                                      await ref
                                          .read(calendarActionsProvider)
                                          .selectCalendar(calendar);
                                    });
                                  },
                          ),
                        const SizedBox(height: 12),
                        _InfoRow(
                          icon: Icons.sync,
                          label: 'Последняя синхронизация',
                          value: value.calendarLastSyncAt == null
                              ? 'ещё не было'
                              : '${formatShortDay(value.calendarLastSyncAt!)}, '
                                    '${formatClock(value.calendarLastSyncAt!)}',
                        ),
                        _InfoRow(
                          icon: Icons.event_available_outlined,
                          label: 'Событий в ближайшие 2 недели',
                          value: '${events.length}',
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _syncNow,
                          icon: _busy
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.refresh, size: 18),
                          label: const Text('Обновить события'),
                        ),
                        const Divider(height: 28),
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Напоминания о тренировках'),
                          subtitle: const Text(
                            'Событие в календаре и локальное уведомление',
                          ),
                          value: value.trainingRemindersEnabled,
                          onChanged: _busy ? null : _setReminders,
                        ),
                        if (value.trainingRemindersEnabled)
                          DropdownButtonFormField<int>(
                            initialValue:
                                _leadValues.contains(
                                  value.trainingReminderMinutes,
                                )
                                ? value.trainingReminderMinutes
                                : 60,
                            decoration: const InputDecoration(
                              labelText: 'Напомнить заранее',
                            ),
                            items: [
                              for (final minutes in _leadValues)
                                DropdownMenuItem(
                                  value: minutes,
                                  child: Text(_leadLabel(minutes)),
                                ),
                            ],
                            onChanged: _busy
                                ? null
                                : (minutes) {
                                    if (minutes == null) return;
                                    _setReminderMinutes(minutes);
                                  },
                          ),
                      ],
                    ),
                  ),
                ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.onErrorContainer),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  static const List<int> _leadValues = [15, 30, 60, 120, 180];

  String _leadLabel(int minutes) {
    if (minutes < 60) return '$minutes минут';
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    return rest == 0 ? '$hours ч' : '$hours ч $rest мин';
  }
}

class _DisabledCard extends StatelessWidget {
  const _DisabledCard({required this.busy, required this.onEnable});

  final bool busy;
  final VoidCallback onEnable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Доступ к календарю не выдан',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Android спросит разрешение на чтение и запись. Без него тренер '
              'не увидит встречи, но остальное приложение продолжит работать.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: busy ? null : onEnable,
              icon: busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.link, size: 20),
              label: Text(busy ? 'Подключаем…' : 'Подключить календарь'),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: theme.textTheme.bodySmall)),
          Text(
            value,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
