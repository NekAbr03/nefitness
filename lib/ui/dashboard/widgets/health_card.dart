import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../data/models/dashboard_data.dart';
import '../../common/format.dart';

/// Карточка «шаги / активные калории / сон» из Health Connect.
class HealthCard extends StatelessWidget {
  const HealthCard({
    super.key,
    required this.data,
    required this.onConnect,
    required this.onReconnect,
    required this.onRefresh,
  });

  final DashboardData data;
  final Future<void> Function() onConnect;
  final Future<void> Function() onReconnect;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final health = data.health;
    final status = data.healthStatus;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.favorite_outline, size: 20, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Активность и сон',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                _StatusChip(status: status),
              ],
            ),
            const SizedBox(height: 16),
            if (status == HealthSyncStatus.unavailable)
              _ConnectBlock(
                text:
                    'Health Connect не найден на устройстве. На Android 13 '
                    'и ниже его нужно установить из Play Store.',
                buttonLabel: 'Установить',
                onPressed: () => _openHealthConnectStore(context),
              )
            else if (status == HealthSyncStatus.permissionDenied)
              _ConnectBlock(
                text:
                    'Приложение ещё не получило доступ к шагам, активности '
                    'и сну. Данные читаются только с вашего разрешения.',
                buttonLabel: 'Разрешить доступ',
                onPressed: onConnect,
                onReconnect: onReconnect,
              )
            else if (status == HealthSyncStatus.error)
              _ConnectBlock(
                text:
                    'Не удалось прочитать Health Connect. Попробуйте '
                    'обновить — данные уже сохранённые останутся на месте.',
                buttonLabel: 'Повторить',
                onPressed: () => onRefresh(),
              )
            else ...[
              Row(
                children: [
                  Expanded(
                    child: _Metric(
                      icon: Icons.directions_walk,
                      value: formatSteps(health?.steps ?? 0),
                      label: 'шаги',
                    ),
                  ),
                  Expanded(
                    child: _Metric(
                      icon: Icons.local_fire_department_outlined,
                      value: formatKcal(health?.activeKcal ?? 0),
                      label: 'актив. ккал',
                    ),
                  ),
                  Expanded(
                    child: _Metric(
                      icon: Icons.bedtime_outlined,
                      value: formatSleep(health?.sleepMinutes),
                      label: 'сон',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                health == null
                    ? 'Данных за сегодня пока нет'
                    : 'Обновлено в ${formatClock(health.syncedAt)} · Health Connect',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _openHealthConnectStore(BuildContext context) async {
    final uri = Uri.parse(
      'https://play.google.com/store/apps/details?id=com.google.android.apps.healthdata',
    );
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось открыть Play Store')),
      );
    }
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final HealthSyncStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    late final Color background;
    late final Color foreground;
    late final String text;

    switch (status) {
      case HealthSyncStatus.synced:
        background = scheme.primaryContainer;
        foreground = scheme.onPrimaryContainer;
        text = 'синхронизировано';
      case HealthSyncStatus.permissionDenied:
        background = scheme.tertiaryContainer;
        foreground = scheme.onTertiaryContainer;
        text = 'нет доступа';
      case HealthSyncStatus.unavailable:
        background = scheme.surfaceContainerHighest;
        foreground = scheme.onSurfaceVariant;
        text = 'недоступно';
      case HealthSyncStatus.error:
        background = scheme.errorContainer;
        foreground = scheme.onErrorContainer;
        text = 'ошибка';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.icon, required this.value, required this.label});

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _ConnectBlock extends StatelessWidget {
  const _ConnectBlock({
    required this.text,
    required this.buttonLabel,
    required this.onPressed,
    this.onReconnect,
  });

  final String text;
  final String buttonLabel;
  final VoidCallback onPressed;
  final VoidCallback? onReconnect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          text,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.tonal(onPressed: onPressed, child: Text(buttonLabel)),
            if (onReconnect != null)
              TextButton(
                onPressed: onReconnect,
                child: const Text('Переспросить'),
              ),
          ],
        ),
      ],
    );
  }
}
