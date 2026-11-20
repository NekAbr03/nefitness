import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/shell_providers.dart';
import '../chat/chat_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../progress/progress_screen.dart';
import '../settings/settings_screen.dart';
import '../workouts/workouts_screen.dart';
import 'nav_tokens.dart';

/// Каркас с плавающей «таблеткой» снизу.
///
/// Четыре раздела живут в общей таблетке, а тренер вынесен в отдельный
/// круглый акцент — как быстрый вход в диалог. Активная вкладка внутри
/// таблетки разворачивается в пилюлю с подписью.
class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final index = ref.watch(selectedTabProvider);
    final select = ref.read(selectedTabProvider.notifier).select;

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
        minimum: const EdgeInsets.fromLTRB(
          NavigationTokens.sideMargin,
          0,
          NavigationTokens.sideMargin,
          NavigationTokens.bottomMargin,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // На узких экранах (360 dp) аккуратно уменьшаем всю панель,
            // чтобы подпись активной вкладки не вызывала overflow.
            return SizedBox(
              width: double.infinity,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.bottomCenter,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _NavPill(selectedIndex: index, onSelect: select),
                    const SizedBox(width: NavigationTokens.gap),
                    _CoachButton(selected: index == 3, onTap: () => select(3)),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _NavPill extends StatelessWidget {
  const _NavPill({required this.selectedIndex, required this.onSelect});

  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(NavigationTokens.pillRadius),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.18),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(NavigationTokens.pillRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Material(
            color: scheme.surfaceContainer.withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(NavigationTokens.pillRadius),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: NavigationTokens.pillPaddingH,
                vertical: NavigationTokens.pillPaddingV,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _NavItem(
                    icon: Icons.today_outlined,
                    selectedIcon: Icons.today,
                    label: 'Сегодня',
                    selected: selectedIndex == 0,
                    onTap: () => onSelect(0),
                  ),
                  _NavItem(
                    icon: Icons.fitness_center_outlined,
                    selectedIcon: Icons.fitness_center,
                    label: 'Тренировки',
                    selected: selectedIndex == 1,
                    onTap: () => onSelect(1),
                  ),
                  _NavItem(
                    icon: Icons.insights_outlined,
                    selectedIcon: Icons.insights,
                    label: 'Прогресс',
                    selected: selectedIndex == 2,
                    onTap: () => onSelect(2),
                  ),
                  _NavItem(
                    icon: Icons.tune_outlined,
                    selectedIcon: Icons.tune,
                    label: 'Настройки',
                    selected: selectedIndex == 4,
                    onTap: () => onSelect(4),
                  ),
                ],
              ),
            ),
          ),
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
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(NavigationTokens.itemRadius),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.symmetric(
              horizontal: selected
                  ? NavigationTokens.itemSelectedPaddingH
                  : NavigationTokens.itemPaddingH,
              vertical: NavigationTokens.itemPaddingV,
            ),
            decoration: BoxDecoration(
              color: selected ? scheme.primaryContainer : Colors.transparent,
              borderRadius: BorderRadius.circular(NavigationTokens.itemRadius),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  selected ? selectedIcon : icon,
                  size: NavigationTokens.iconSize,
                  color: selected
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  child: selected
                      ? Padding(
                          padding: const EdgeInsets.only(
                            left: NavigationTokens.itemGap,
                          ),
                          child: Text(
                            label,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.fade,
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
      ),
    );
  }
}

class _CoachButton extends StatelessWidget {
  const _CoachButton({required this.selected, required this.onTap});

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Semantics(
      button: true,
      selected: selected,
      label: 'Тренер',
      child: Tooltip(
        message: 'Тренер',
        child: Material(
          color: selected ? scheme.primary : scheme.primaryContainer,
          elevation: selected ? 8 : 3,
          shadowColor: scheme.primary.withValues(alpha: 0.35),
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: NavigationTokens.coachDiameter,
              height: NavigationTokens.coachDiameter,
              child: Icon(
                selected ? Icons.psychology : Icons.psychology_outlined,
                size: NavigationTokens.coachIconSize,
                color: selected ? scheme.onPrimary : scheme.onPrimaryContainer,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
