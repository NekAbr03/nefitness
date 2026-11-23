import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/day_key.dart';
import '../../data/models/dashboard_data.dart';
import '../../data/models/enums.dart';
import '../../data/models/food_entry.dart';
import '../../data/models/food_product.dart';
import '../../providers/app_providers.dart';
import '../../providers/dashboard_providers.dart';
import '../../providers/food_providers.dart';
import '../../providers/schedule_providers.dart';
import '../common/format.dart';
import '../food/entry_sheets.dart';
import '../food/food_capture_sheet.dart';
import 'widgets/calorie_summary_card.dart';
import 'widgets/health_card.dart';
import 'widgets/meal_section.dart';

/// Экран «Сегодня»: КБЖУ, дефицит, Health Connect и дневник за выбранный день.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(healthSyncProvider);
    ref.invalidate(dashboardProvider);
    ref.invalidate(todayEntriesProvider);
    ref.invalidate(quickProductsProvider);
    await ref.read(dashboardProvider.future);
  }

  Future<void> _connectHealth(
    BuildContext context,
    WidgetRef ref, {
    bool force = false,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final service = ref.read(healthServiceProvider);

    final available = await service.isAvailable();
    if (!available) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Health Connect не найден. Установите его из Play Store.',
          ),
        ),
      );
      return;
    }

    final activity = await Permission.activityRecognition.request();
    if (!activity.isGranted) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Без доступа к активности шаги недоступны'),
        ),
      );
      return;
    }

    final granted = await service.requestPermissions(force: force);
    if (!granted) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Health Connect не выдал разрешения. Проверьте доступ в '
            'Health Connect → Разрешения.',
          ),
        ),
      );
    }

    ref.invalidate(healthSyncProvider);
    ref.invalidate(dashboardProvider);
  }

  Future<void> _deleteEntry(
    BuildContext context,
    WidgetRef ref,
    FoodEntry entry,
  ) async {
    final id = entry.id;
    if (id == null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(foodActionsProvider).deleteEntry(id);
      messenger.showSnackBar(
        SnackBar(content: Text('«${entry.name}» удалено')),
      );
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Не удалось удалить: $error')),
      );
    }
  }

  Future<void> _moveEntry(
    BuildContext context,
    WidgetRef ref,
    FoodEntry entry,
    MealType meal,
  ) async {
    if (entry.mealType == meal) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(foodActionsProvider)
          .updateEntry(entry.copyWith(mealType: meal));
      messenger.showSnackBar(
        SnackBar(
          content: Text('«${entry.name}» → ${meal.label.toLowerCase()}'),
        ),
      );
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Не удалось перенести: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(selectedDayProvider);
    final isToday = day == todayKey();
    final dashboard = ref.watch(dashboardProvider);
    final schedule = ref.watch(effectiveWorkDayProvider(day)).asData?.value;
    final entries =
        ref.watch(todayEntriesProvider).asData?.value ?? const <FoodEntry>[];
    final quickProducts =
        ref.watch(quickProductsProvider).asData?.value ?? const <FoodProduct>[];
    final theme = Theme.of(context);

    final data = dashboard.asData?.value;
    final subtitle = dashboard.isLoading
        ? 'Загружаем данные…'
        : data == null
        ? 'Не удалось загрузить день'
        : data.expenditure == null
        ? 'Добавьте вес, чтобы увидеть расход'
        : 'BMR ${formatKcal(data.bmr ?? 0)} · '
              '${data.expenditureUsesHealth ? 'активность ${formatKcal(data.health?.activeKcal ?? 0)}' : 'коэффициент ${data.profile.activityFactor.toStringAsFixed(2)}'}';

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragEnd: (details) {
            final velocity = details.primaryVelocity ?? 0;
            if (velocity.abs() < 120) return;
            if (velocity < 0) {
              if (day.compareTo(todayKey()) >= 0) return;
              ref.read(selectedDayProvider.notifier).shift(1);
            } else {
              ref.read(selectedDayProvider.notifier).shift(-1);
            }
          },
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
                child: _DayHeader(
                  day: day,
                  isToday: isToday,
                  subtitle: subtitle,
                  workDay: schedule?.type,
                  onPrevious: () =>
                      ref.read(selectedDayProvider.notifier).shift(-1),
                  onNext: day.compareTo(todayKey()) >= 0
                      ? null
                      : () => ref.read(selectedDayProvider.notifier).shift(1),
                  onToday: () =>
                      ref.read(selectedDayProvider.notifier).goToToday(),
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () => _refresh(ref),
                  child: dashboard.when(
                    loading: () => ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 24, 16, 160),
                      children: const [
                        Center(child: CircularProgressIndicator()),
                      ],
                    ),
                    error: (error, stackTrace) => ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 160),
                      children: [
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Не удалось загрузить день',
                                  style: theme.textTheme.titleMedium,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  '$error',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                FilledButton(
                                  onPressed: () => _refresh(ref),
                                  child: const Text('Повторить'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    data: (value) => _DashboardBody(
                      data: value,
                      entries: entries,
                      quickProducts: quickProducts,
                      onConnect: () => _connectHealth(context, ref),
                      onReconnect: () =>
                          _connectHealth(context, ref, force: true),
                      onRefresh: () => _refresh(ref),
                      onDeleteEntry: (entry) =>
                          _deleteEntry(context, ref, entry),
                      onMoveEntry: (entry, meal) =>
                          _moveEntry(context, ref, entry, meal),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 96),
        child: FloatingActionButton.extended(
          heroTag: 'add-food',
          onPressed: () => showFoodCaptureSheet(context, day: day),
          icon: const Icon(Icons.add),
          label: const Text('Добавить еду'),
        ),
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({
    required this.day,
    required this.isToday,
    required this.subtitle,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
    this.workDay,
  });

  final String day;
  final bool isToday;
  final String subtitle;
  final VoidCallback onPrevious;
  final VoidCallback? onNext;
  final VoidCallback onToday;
  final WorkDayType? workDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        IconButton(
          tooltip: 'Предыдущий день',
          onPressed: onPrevious,
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                formatDayTitle(dayStart(day)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  if (workDay != null) ...[
                    _WorkDayChip(type: workDay!),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (!isToday)
          TextButton(onPressed: onToday, child: const Text('Сегодня')),
        IconButton(
          tooltip: 'Следующий день',
          onPressed: onNext,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }
}

class _WorkDayChip extends StatelessWidget {
  const _WorkDayChip({required this.type});

  final WorkDayType type;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isShift = type == WorkDayType.shift;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: isShift
            ? scheme.primaryContainer
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isShift ? Icons.work_outline : Icons.weekend_outlined,
            size: 12,
            color: isShift
                ? scheme.onPrimaryContainer
                : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 4),
          Text(
            type.label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: isShift
                  ? scheme.onPrimaryContainer
                  : scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardBody extends StatelessWidget {
  const _DashboardBody({
    required this.data,
    required this.entries,
    required this.quickProducts,
    required this.onConnect,
    required this.onReconnect,
    required this.onRefresh,
    required this.onDeleteEntry,
    required this.onMoveEntry,
  });

  final DashboardData data;
  final List<FoodEntry> entries;
  final List<FoodProduct> quickProducts;
  final Future<void> Function() onConnect;
  final Future<void> Function() onReconnect;
  final VoidCallback onRefresh;
  final ValueChanged<FoodEntry> onDeleteEntry;
  final Future<void> Function(FoodEntry entry, MealType meal) onMoveEntry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final day = data.day;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 160),
      children: [
        CalorieSummaryCard(
          data: data,
          onEditWeight: () => showWeightSheet(context, day: day),
        ),
        const SizedBox(height: 12),
        HealthCard(
          data: data,
          onConnect: onConnect,
          onReconnect: onReconnect,
          onRefresh: onRefresh,
        ),
        const SizedBox(height: 12),
        if (quickProducts.isNotEmpty) ...[
          const SizedBox(height: 16),
          _QuickProductsRow(products: quickProducts, day: day),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text(
                'Дневник',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '${formatKcal(data.eatenKcal)} ккал',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (entries.isEmpty)
          _EmptyDiary(onAdd: () => showFoodCaptureSheet(context, day: day))
        else
          for (final meal in MealType.values)
            DragTarget<FoodEntry>(
              onWillAcceptWithDetails: (details) {
                final entry = details.data;
                if (entry.mealType == meal) return false;
                // В «Напитки» можно переносить только напитки, а напитки —
                // только внутри «Напитков».
                if (meal == MealType.drinks) return entry.isDrink;
                return !entry.isDrink;
              },
              onAcceptWithDetails: (details) => onMoveEntry(details.data, meal),
              builder: (context, candidate, rejected) => MealSection(
                meal: meal,
                highlighted: candidate.isNotEmpty,
                entries: entries
                    .where((entry) => entry.mealType == meal)
                    .toList(),
                onAdd: () =>
                    showFoodCaptureSheet(context, initialMeal: meal, day: day),
                onEdit: (entry) => showEditEntrySheet(context, entry),
                onDelete: onDeleteEntry,
              ),
            ),
      ],
    );
  }
}

class _QuickProductsRow extends StatelessWidget {
  const _QuickProductsRow({required this.products, required this.day});

  final List<FoodProduct> products;
  final String day;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Быстрое добавление',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 46,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: products.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final product = products[index];
              return ActionChip(
                avatar: const Icon(Icons.bolt, size: 18),
                label: Text(product.name),
                tooltip: '${formatKcal(product.per100.kcal)} ккал / 100 г',
                onPressed: () => showQuickAddSheet(context, product, day: day),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _EmptyDiary extends StatelessWidget {
  const _EmptyDiary({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            Icon(
              Icons.restaurant_outlined,
              size: 34,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 10),
            Text(
              'За этот день ещё ничего не записано',
              style: theme.textTheme.titleSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              'Опишите еду текстом, пришлите фото или отсканируйте штрихкод.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            FilledButton.tonalIcon(
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: const Text('Добавить еду'),
            ),
          ],
        ),
      ),
    );
  }
}
