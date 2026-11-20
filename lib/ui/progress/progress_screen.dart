import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/enums.dart';
import '../../data/models/measurement.dart';
import '../../providers/app_providers.dart';
import '../../providers/dashboard_providers.dart';
import '../common/format.dart';
import '../food/entry_sheets.dart';

/// Экран прогресса: график веса, состав тела и история замеров.
class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final measurements = ref.watch(measurementsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Прогресс'),
        actions: [
          IconButton(
            tooltip: 'Добавить замер',
            onPressed: () => showWeightSheet(context),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: measurements.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Не удалось загрузить замеры: $error'),
          ),
        ),
        data: (items) {
          if (items.isEmpty) {
            return _EmptyProgress(onAdd: () => showWeightSheet(context));
          }

          final latest = items.first;
          final previous = items.length > 1 ? items[1] : null;
          final delta = previous == null
              ? null
              : latest.weightKg - previous.weightKg;
          final chartItems = items.reversed.toList(growable: false);
          final chartSlice = chartItems.length > 40
              ? chartItems.sublist(chartItems.length - 40)
              : chartItems;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 112),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Текущий вес',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            latest.weightKg.toStringAsFixed(1),
                            style: theme.textTheme.displaySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6, left: 4),
                            child: Text(
                              'кг',
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          const Spacer(),
                          if (delta != null)
                            _DeltaChip(delta: delta)
                          else
                            TextButton(
                              onPressed: () => showWeightSheet(context),
                              child: const Text('Добавить ещё'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _WeightChart(
                        points: chartSlice.map((m) => m.weightKg).toList(),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Text(
                            formatShortDay(chartSlice.first.measuredAt),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            formatShortDay(chartSlice.last.measuredAt),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _Stat(
                          label: 'Жир',
                          value: latest.bodyFatPct == null
                              ? '—'
                              : '${latest.bodyFatPct!.toStringAsFixed(1)}%',
                        ),
                      ),
                      Expanded(
                        child: _Stat(
                          label: 'Мышцы',
                          value: latest.muscleMassKg == null
                              ? '—'
                              : '${latest.muscleMassKg!.toStringAsFixed(1)} кг',
                        ),
                      ),
                      Expanded(
                        child: _Stat(
                          label: 'BMR',
                          value: latest.bmrKcal == null
                              ? '—'
                              : '${latest.bmrKcal!.round()}',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'История замеров',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              for (final measurement in items)
                _MeasurementTile(
                  measurement: measurement,
                  onDelete: () => _delete(context, ref, measurement),
                ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    Measurement measurement,
  ) async {
    final id = measurement.id;
    if (id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Удалить замер?'),
        content: Text(
          '${measurement.weightKg.toStringAsFixed(1)} кг · '
          '${formatShortDay(measurement.measuredAt)}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await ref.read(appDatabaseProvider).measurements.delete(id);
    ref.invalidate(measurementsProvider);
    ref.invalidate(dashboardProvider);
  }
}

class _DeltaChip extends StatelessWidget {
  const _DeltaChip({required this.delta});

  final double delta;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final down = delta < 0;
    final flat = delta.abs() < 0.05;
    final color = flat
        ? scheme.onSurfaceVariant
        : down
        ? scheme.primary
        : scheme.error;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            flat
                ? Icons.remove
                : down
                ? Icons.south
                : Icons.north,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            '${delta.abs().toStringAsFixed(1)} кг',
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _WeightChart extends StatelessWidget {
  const _WeightChart({required this.points});

  final List<double> points;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 150,
      child: CustomPaint(
        painter: _WeightChartPainter(
          points: points,
          line: scheme.primary,
          fill: scheme.primary.withValues(alpha: 0.12),
          grid: scheme.outlineVariant.withValues(alpha: 0.5),
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _WeightChartPainter extends CustomPainter {
  _WeightChartPainter({
    required this.points,
    required this.line,
    required this.fill,
    required this.grid,
  });

  final List<double> points;
  final Color line;
  final Color fill;
  final Color grid;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 1; i <= 3; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final minValue = points.reduce((a, b) => a < b ? a : b);
    final maxValue = points.reduce((a, b) => a > b ? a : b);
    final range = (maxValue - minValue).abs() < 0.1 ? 1.0 : maxValue - minValue;

    Offset pointAt(int index) {
      final x = points.length == 1
          ? size.width / 2
          : size.width * index / (points.length - 1);
      final normalized = (points[index] - minValue) / range;
      final y = size.height - normalized * (size.height - 16) - 8;
      return Offset(x, y);
    }

    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final point = pointAt(i);
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }

    final fillPath = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(fillPath, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final dotPaint = Paint()..color = line;
    if (points.length <= 20) {
      for (var i = 0; i < points.length; i++) {
        canvas.drawCircle(pointAt(i), 3, dotPaint);
      }
    } else {
      canvas.drawCircle(pointAt(points.length - 1), 4, dotPaint);
    }
  }

  @override
  bool shouldRepaint(_WeightChartPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.line != line ||
      oldDelegate.fill != fill ||
      oldDelegate.grid != grid;
}

class _MeasurementTile extends StatelessWidget {
  const _MeasurementTile({required this.measurement, required this.onDelete});

  final Measurement measurement;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parts = <String>[
      '${measurement.weightKg.toStringAsFixed(1)} кг',
      if (measurement.bodyFatPct != null)
        'жир ${measurement.bodyFatPct!.toStringAsFixed(1)}%',
      if (measurement.muscleMassKg != null)
        'мышцы ${measurement.muscleMassKg!.toStringAsFixed(1)}',
      if (measurement.bmrKcal != null) 'BMR ${measurement.bmrKcal!.round()}',
    ];

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(
          measurement.source == MeasurementSource.coach
              ? Icons.auto_awesome
              : Icons.monitor_weight_outlined,
          color: theme.colorScheme.primary,
        ),
        title: Text(
          formatShortDay(measurement.measuredAt),
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          parts.join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: IconButton(
          tooltip: 'Удалить',
          onPressed: onDelete,
          icon: const Icon(Icons.delete_outline, size: 20),
        ),
      ),
    );
  }
}

class _EmptyProgress extends StatelessWidget {
  const _EmptyProgress({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.show_chart, size: 40, color: theme.colorScheme.primary),
            const SizedBox(height: 10),
            Text('Пока нет замеров', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(
              'Добавьте вес — появится график динамики.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Добавить замер'),
            ),
          ],
        ),
      ),
    );
  }
}
