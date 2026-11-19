import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../data/models/dashboard_data.dart';
import '../../common/format.dart';

/// Главная карточка дня: кольцо калорий, расход и коридор дефицита.
class CalorieSummaryCard extends StatelessWidget {
  const CalorieSummaryCard({
    super.key,
    required this.data,
    required this.onEditWeight,
  });

  final DashboardData data;
  final VoidCallback onEditWeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Калории',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                _DeficitChip(
                  deficit: data.deficit,
                  inCorridor: data.inDeficitCorridor,
                  targetDeficit: data.profile.targetDeficitKcal,
                  hasWeight: !data.needsWeight,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onEditWeight,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.monitor_weight_outlined, size: 18),
                label: Text(
                  data.latestMeasurement == null
                      ? 'Добавить вес'
                      : 'Вес ${formatWeight(data.latestMeasurement!.weightKg)} кг'
                            '${data.latestMeasurement!.bodyFatPct == null ? '' : ' · ${data.latestMeasurement!.bodyFatPct!.toStringAsFixed(1)}%'}'
                            ' · изменить',
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _CalorieRing(
                  eatenKcal: data.eatenKcal,
                  targetKcal: data.calorieTarget,
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: data.needsWeight
                      ? _WeightPrompt(onEditWeight: onEditWeight)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _StatLine(
                              label: 'Съедено',
                              value: '${formatKcal(data.eatenKcal)} ккал',
                            ),
                            const SizedBox(height: 8),
                            _StatLine(
                              label: 'Расход',
                              value: data.expenditure == null
                                  ? '—'
                                  : '${formatKcal(data.expenditure!)} ккал',
                              hint: data.expenditureUsesHealth
                                  ? 'BMR + активность'
                                  : 'BMR × активность',
                            ),
                            const SizedBox(height: 8),
                            _StatLine(
                              label: 'Цель',
                              value: data.calorieTarget == null
                                  ? '—'
                                  : '${data.calorieTarget} ккал',
                              hint: data.calorieTarget == null
                                  ? null
                                  : 'дефицит ${data.profile.targetDeficitKcal}',
                            ),
                          ],
                        ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Divider(
              height: 1,
              color: scheme.outlineVariant.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 16),
            _MacroBar(
              label: 'Белки',
              value: data.eaten.proteinG,
              target: data.proteinTargetG,
              color: scheme.primary,
            ),
            const SizedBox(height: 12),
            _MacroBar(
              label: 'Жиры',
              value: data.eaten.fatG,
              target: data.fatTargetG,
              color: scheme.tertiary,
            ),
            const SizedBox(height: 12),
            _MacroBar(
              label: 'Углеводы',
              value: data.eaten.carbsG,
              target: data.carbsTargetG,
              color: scheme.secondary,
            ),
          ],
        ),
      ),
    );
  }
}

class _CalorieRing extends StatelessWidget {
  const _CalorieRing({required this.eatenKcal, required this.targetKcal});

  final double eatenKcal;
  final int? targetKcal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final target = targetKcal;
    final progress = target == null || target <= 0
        ? 0.0
        : (eatenKcal / target).clamp(0.0, 1.0).toDouble();
    final remaining = target == null ? null : target.toDouble() - eatenKcal;
    final over = remaining != null && remaining < 0;

    return SizedBox(
      width: 132,
      height: 132,
      child: CustomPaint(
        painter: _RingPainter(
          progress: progress,
          color: over ? scheme.error : scheme.primary,
          track: scheme.surfaceContainerHighest,
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                remaining == null
                    ? formatKcal(eatenKcal)
                    : formatKcal(remaining.abs()),
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: over ? scheme.error : scheme.onSurface,
                ),
              ),
              Text(
                remaining == null
                    ? 'съедено'
                    : over
                    ? 'перебор'
                    : 'осталось',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.color,
    required this.track,
  });

  final double progress;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.09;
    final rect = Offset.zero & size;
    final inner = rect.deflate(stroke / 2);

    final background = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawArc(inner, 0, math.pi * 2, false, background);

    if (progress <= 0) return;

    final foreground = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(
      inner,
      -math.pi / 2,
      math.pi * 2 * progress,
      false,
      foreground,
    );
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.track != track;
}

class _StatLine extends StatelessWidget {
  const _StatLine({required this.label, required this.value, this.hint});

  final String label;
  final String value;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        if (hint != null)
          Text(
            hint!,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
            ),
          ),
      ],
    );
  }
}

class _MacroBar extends StatelessWidget {
  const _MacroBar({
    required this.label,
    required this.value,
    required this.target,
    required this.color,
  });

  final String label;
  final double value;
  final double? target;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final targetValue = target ?? 0;
    final progress = targetValue <= 0
        ? 0.0
        : (value / targetValue).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
            Text(
              target == null || target! <= 0
                  ? '${formatGrams(value)} г'
                  : '${formatGrams(value)} / ${formatGrams(target!)} г',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 8,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}

class _DeficitChip extends StatelessWidget {
  const _DeficitChip({
    required this.deficit,
    required this.inCorridor,
    required this.targetDeficit,
    required this.hasWeight,
  });

  final double? deficit;
  final bool inCorridor;
  final int targetDeficit;
  final bool hasWeight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final value = deficit;

    late final Color background;
    late final Color foreground;
    late final IconData icon;
    late final String text;

    if (!hasWeight || value == null) {
      background = scheme.surfaceContainerHighest;
      foreground = scheme.onSurfaceVariant;
      icon = Icons.info_outline;
      text = 'Нужен вес';
    } else if (value < 0) {
      background = scheme.errorContainer;
      foreground = scheme.onErrorContainer;
      icon = Icons.trending_up;
      text = 'Профицит ${formatKcal(value.abs())}';
    } else if (inCorridor) {
      background = scheme.primaryContainer;
      foreground = scheme.onPrimaryContainer;
      icon = Icons.check_circle;
      text = 'В коридоре ${formatKcal(value)}';
    } else if (value > targetDeficit) {
      background = scheme.tertiaryContainer;
      foreground = scheme.onTertiaryContainer;
      icon = Icons.trending_down;
      text = 'Дефицит ${formatKcal(value)}';
    } else {
      background = scheme.secondaryContainer;
      foreground = scheme.onSecondaryContainer;
      icon = Icons.remove_circle_outline;
      text = 'Дефицит ${formatKcal(value)}';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: foreground),
          const SizedBox(width: 6),
          Text(
            text,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _WeightPrompt extends StatelessWidget {
  const _WeightPrompt({required this.onEditWeight});

  final VoidCallback onEditWeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Укажите вес, чтобы посчитать BMR и расход.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.tonalIcon(
          onPressed: onEditWeight,
          icon: const Icon(Icons.monitor_weight_outlined, size: 18),
          label: const Text('Ввести вес'),
        ),
      ],
    );
  }
}
