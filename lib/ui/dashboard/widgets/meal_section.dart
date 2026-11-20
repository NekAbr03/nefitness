import 'package:flutter/material.dart';

import '../../../data/models/enums.dart';
import '../../../data/models/food_entry.dart';
import '../../../data/models/nutrition_facts.dart';
import '../../common/format.dart';

/// Секция одного приёма пищи: заголовок, сумма и список записей.
class MealSection extends StatelessWidget {
  const MealSection({
    super.key,
    required this.meal,
    required this.entries,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    this.highlighted = false,
  });

  final MealType meal;
  final List<FoodEntry> entries;
  final VoidCallback onAdd;
  final ValueChanged<FoodEntry> onEdit;
  final ValueChanged<FoodEntry> onDelete;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final totals = entries.fold(
      NutritionFacts.zero,
      (sum, entry) => sum + entry.facts,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        color: highlighted
            ? theme.colorScheme.secondaryContainer
            : theme.colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: highlighted ? theme.colorScheme.primary : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      meal.label,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (entries.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Text(
                        '${formatKcal(totals.kcal)} ккал',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  IconButton(
                    tooltip: 'Добавить в ${meal.label.toLowerCase()}',
                    onPressed: onAdd,
                    icon: const Icon(Icons.add, size: 20),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              if (entries.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 2, bottom: 6),
                  child: Text(
                    'Пока пусто',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                ...entries.map(
                  (entry) => _EntryTile(
                    entry: entry,
                    onEdit: () => onEdit(entry),
                    onDelete: () => onDelete(entry),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({
    required this.entry,
    required this.onEdit,
    required this.onDelete,
  });

  final FoodEntry entry;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Dismissible(
      key: ValueKey('food-entry-${entry.id}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        decoration: BoxDecoration(
          color: scheme.errorContainer,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(Icons.delete_outline, color: scheme.onErrorContainer),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(2, 8, 2, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      entry.isDrink
                          ? formatMl(entry.volumeMl)
                          : '${formatGrams(entry.grams)} г · Б ${formatGrams(entry.facts.proteinG)} · '
                                'Ж ${formatGrams(entry.facts.fatG)} · У ${formatGrams(entry.facts.carbsG)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatKcal(entry.facts.kcal),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              MenuAnchor(
                menuChildren: [
                  MenuItemButton(
                    onPressed: onEdit,
                    child: const Text('Изменить'),
                  ),
                  MenuItemButton(
                    onPressed: onDelete,
                    child: const Text('Удалить'),
                  ),
                ],
                builder: (context, controller, child) =>
                    LongPressDraggable<FoodEntry>(
                      data: entry,
                      hapticFeedbackOnStart: true,
                      dragAnchorStrategy: pointerDragAnchorStrategy,
                      feedback: _DragChip(entry: entry),
                      childWhenDragging: Opacity(
                        opacity: 0.35,
                        child: Icon(
                          Icons.more_vert,
                          size: 18,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      child: IconButton(
                        tooltip: null,
                        onPressed: () => controller.isOpen
                            ? controller.close()
                            : controller.open(),
                        icon: Icon(
                          Icons.more_vert,
                          size: 18,
                          color: scheme.onSurfaceVariant,
                        ),
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DragChip extends StatelessWidget {
  const _DragChip({required this.entry});

  final FoodEntry entry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 240),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: scheme.inverseSurface,
          borderRadius: BorderRadius.circular(14),
          boxShadow: const [
            BoxShadow(
              blurRadius: 12,
              offset: Offset(0, 4),
              color: Color(0x33000000),
            ),
          ],
        ),
        child: Text(
          entry.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: scheme.onInverseSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
