import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/db/database_stats.dart';
import '../providers/app_providers.dart';

/// Диагностический экран локального слоя: показывает, что база открыта,
/// миграции применены, а таблицы доступны на чтение.
///
/// На этапе 2 этот экран заменяется дашбордом «Сегодня», но сам виджет остаётся
/// полезным в настройках.
class DatabaseStatusScreen extends ConsumerWidget {
  const DatabaseStatusScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(databaseStatsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('neFitness'),
        actions: [
          IconButton(
            tooltip: 'Обновить',
            onPressed: () => ref.invalidate(databaseStatsProvider),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: stats.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => _ErrorView(
          message: '$error',
          onRetry: () => ref.invalidate(databaseStatsProvider),
        ),
        data: (value) => _StatsBody(stats: value),
      ),
    );
  }
}

class _StatsBody extends StatelessWidget {
  const _StatsBody({required this.stats});

  final DatabaseStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Text('Локальная база', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text(
          'Данные не покидают устройство: SQLite лежит в приватной папке приложения.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                _InfoRow(
                  label: 'Версия схемы',
                  value: 'v${stats.schemaVersion}',
                ),
                const Divider(height: 1),
                _InfoRow(
                  label: 'Размер',
                  value: '${stats.sizeMb.toStringAsFixed(2)} МБ',
                ),
                const Divider(height: 1),
                _InfoRow(label: 'Файл', value: stats.path, wrap: true),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                _CountRow(
                  icon: Icons.inventory_2_outlined,
                  label: 'Продукты в библиотеке',
                  value: stats.productCount,
                ),
                const Divider(height: 1),
                _CountRow(
                  icon: Icons.restaurant_outlined,
                  label: 'Записи дневника',
                  value: stats.entryCount,
                ),
                const Divider(height: 1),
                _CountRow(
                  icon: Icons.monitor_weight_outlined,
                  label: 'Замеры тела',
                  value: stats.measurementCount,
                ),
                const Divider(height: 1),
                _CountRow(
                  icon: Icons.directions_walk,
                  label: 'Дни Health Connect',
                  value: stats.healthDayCount,
                ),
                const Divider(height: 1),
                _CountRow(
                  icon: Icons.fitness_center,
                  label: 'Тренировки',
                  value: stats.workoutCount,
                ),
                const Divider(height: 1),
                _CountRow(
                  icon: Icons.psychology_alt_outlined,
                  label: 'Факты в памяти тренера',
                  value: stats.memoryCount,
                ),
                const Divider(height: 1),
                _CountRow(
                  icon: Icons.event_outlined,
                  label: 'События календаря в кэше',
                  value: stats.calendarEventCount,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, this.wrap = false});

  final String label;
  final String value;
  final bool wrap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelWidget = Text(
      label,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    final valueWidget = Text(
      value,
      textAlign: wrap ? TextAlign.end : TextAlign.start,
      style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: wrap
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [labelWidget, const SizedBox(height: 4), valueWidget],
            )
          : Row(
              children: [
                Expanded(child: labelWidget),
                const SizedBox(width: 12),
                valueWidget,
              ],
            ),
    );
  }
}

class _CountRow extends StatelessWidget {
  const _CountRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
          Text(
            '$value',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 40, color: theme.colorScheme.error),
            const SizedBox(height: 12),
            Text(
              'Не удалось прочитать базу',
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Повторить')),
          ],
        ),
      ),
    );
  }
}
