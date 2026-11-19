import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/shell_providers.dart';
import '../chat/chat_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../progress/progress_screen.dart';
import '../settings/settings_screen.dart';
import '../workouts/workouts_screen.dart';

/// Каркас с плавающей «таблеткой» снизу: активная вкладка разворачивается
/// в пилюлю с подписью, остальные — только иконки (как в Google Photos).
class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final index = ref.watch(selectedTabProvider);

    return Scaffold(
      extendBody: false,
      body: IndexedStack(
        index: index,
        children: const [
          DashboardScreen(),
          WorkoutsScreen(),
          ProgressScreen(),
          ChatScreen(),
          SettingsScreen(),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(36),
                boxShadow: [
                  BoxShadow(
                    color: scheme.shadow.withValues(alpha: 0.25),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Material(
                color: scheme.surfaceContainer,
                borderRadius: BorderRadius.circular(36),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _NavItem(
                        icon: Icons.today_outlined,
                        selectedIcon: Icons.today,
                        label: 'Сегодня',
                        selected: index == 0,
                        onTap: () =>
                            ref.read(selectedTabProvider.notifier).select(0),
                      ),
                      _NavItem(
                        icon: Icons.fitness_center_outlined,
                        selectedIcon: Icons.fitness_center,
                        label: 'Тренировки',
                        selected: index == 1,
                        onTap: () =>
                            ref.read(selectedTabProvider.notifier).select(1),
                      ),
                      _NavItem(
                        icon: Icons.insights_outlined,
                        selectedIcon: Icons.insights,
                        label: 'Прогресс',
                        selected: index == 2,
                        onTap: () =>
                            ref.read(selectedTabProvider.notifier).select(2),
                      ),
                      _NavItem(
                        icon: Icons.psychology_outlined,
                        selectedIcon: Icons.psychology,
                        label: 'Тренер',
                        selected: index == 3,
                        onTap: () =>
                            ref.read(selectedTabProvider.notifier).select(3),
                      ),
                      _NavItem(
                        icon: Icons.tune_outlined,
                        selectedIcon: Icons.tune,
                        label: 'Настройки',
                        selected: index == 4,
                        onTap: () =>
                            ref.read(selectedTabProvider.notifier).select(4),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.symmetric(
            horizontal: selected ? 12 : 9,
            vertical: 10,
          ),
          decoration: BoxDecoration(
            color: selected ? scheme.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                selected ? selectedIcon : icon,
                size: 20,
                color: selected
                    ? scheme.onPrimaryContainer
                    : scheme.onSurfaceVariant,
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: selected
                    ? Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          label,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: scheme.onPrimaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
