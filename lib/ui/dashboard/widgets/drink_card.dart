import 'package:flutter/material.dart';

import '../../../data/models/enums.dart';
import '../../../data/models/food_entry.dart';
import '../../common/format.dart';

/// Карточка воды и других напитков за день.
class DrinkCard extends StatelessWidget {
  const DrinkCard({
    super.key,
    required this.drinks,
    required this.goalMl,
    required this.onAddWater,
    required this.onAddDrink,
  });

  final List<FoodEntry> drinks;
  final int goalMl;
  final ValueChanged<double> onAddWater;
  final VoidCallback onAddDrink;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final waterMl = drinks
        .where((entry) => entry.drinkKind == DrinkKind.water)
        .fold<double>(0, (sum, entry) => sum + entry.volumeMl);
    final progress = goalMl <= 0 ? 0.0 : (waterMl / goalMl).clamp(0.0, 1.0);
    final others = <DrinkKind, double>{};
    for (final entry in drinks) {
      final kind = entry.drinkKind;
      if (kind == null || kind == DrinkKind.water) continue;
      others.update(
        kind,
        (value) => value + entry.volumeMl,
        ifAbsent: () => entry.volumeMl,
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.water_drop_outlined,
                  size: 20,
                  color: scheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Вода',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '${formatLiters(waterMl)} / ${formatLiters(goalMl.toDouble())}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 2),
                IconButton(
                  tooltip: 'Добавить напиток',
                  onPressed: onAddDrink,
                  icon: const Icon(Icons.local_cafe_outlined, size: 20),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(value: progress, minHeight: 8),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () => onAddWater(250),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('250 мл'),
                ),
                OutlinedButton.icon(
                  onPressed: () => onAddWater(500),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('500 мл'),
                ),
              ],
            ),
            if (others.isNotEmpty) ...[
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 2,
                children: [
                  for (final entry in others.entries)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        '${entry.key.label} · ${formatMl(entry.value)}',
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
