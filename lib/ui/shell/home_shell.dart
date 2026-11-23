import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/day_key.dart';
import '../../providers/app_providers.dart';
import '../../providers/calendar_providers.dart';
import '../../providers/chat_providers.dart';
import '../../providers/dashboard_providers.dart';
import '../../providers/shell_providers.dart';
import '../../providers/shortcut_providers.dart';
import '../../providers/widget_providers.dart';
import '../../providers/workout_providers.dart';
import '../chat/chat_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../food/food_capture_sheet.dart';
import '../progress/progress_screen.dart';
import '../settings/settings_screen.dart';
import '../workouts/workout_session_screen.dart';
import '../workouts/workouts_screen.dart';
import 'nav_tokens.dart';

/// Каркас с плавающей «таблеткой» снизу.
///
/// Четыре раздела живут в общей таблетке, а тренер вынесен в отдельный
/// круглый акцент — как быстрый вход в диалог. Активная вкладка внутри
/// таблетки разворачивается в пилюлю с подписью.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell>
    with WidgetsBindingObserver {
  static const String _advicePrompt = 'Что посоветуешь сейчас делать?';

  StreamSubscription<String>? _shortcutSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final shortcuts = ref.read(shortcutServiceProvider);
    _shortcutSub = shortcuts.actions.listen((action) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_handleShortcut(action));
      });
    });
    unawaited(shortcuts.init());

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await ref.read(dashboardProvider.future);
      } catch (_) {
        // Дашборд сам покажет ошибку; виджет обновим по последним данным.
      }
      await _updateWidget();
    });
  }

  @override
  void dispose() {
    unawaited(_shortcutSub?.cancel());
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    unawaited(_refreshWidgetData());
  }

  Future<void> _refreshWidgetData() async {
    // Окно синхронизации календаря считается от «сегодня»; после resume
    // (в т.ч. на следующий день) пересобираем его, чтобы смены не отставали.
    ref.invalidate(calendarSyncProvider);
    try {
      await ref
          .read(healthServiceProvider)
          .syncDay(ref.read(appDatabaseProvider), todayKey());
    } catch (_) {
      // Нет Health Connect или разрешений — виджет покажет последние данные.
    }
    await _updateWidget();
  }

  Future<void> _updateWidget() async {
    if (!mounted) return;
    await ref.read(widgetServiceProvider).update();
  }

  Future<void> _handleShortcut(String action) async {
    final navigator = Navigator.of(context);
    navigator.popUntil((route) => route.isFirst);
    switch (action) {
      case 'add_food':
        ref.read(selectedTabProvider.notifier).select(0);
        await showFoodCaptureSheet(context, day: todayKey());
        break;
      case 'start_workout':
        await _startTodayWorkout();
        break;
      case 'coach_advice':
        ref.read(selectedTabProvider.notifier).select(3);
        await ref.read(chatControllerProvider.notifier).send(_advicePrompt);
        break;
    }
  }

  Future<void> _startTodayWorkout() async {
    ref.read(selectedDayProvider.notifier).goToToday();
    final selected = await ref.read(selectedWorkoutProvider.future);
    if (!mounted) return;

    final programDay = selected.programDay;
    if (programDay == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Сегодня отдых')));
      return;
    }
    if (selected.entries.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('В программе пока нет упражнений')),
      );
      return;
    }

    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => WorkoutSessionScreen(
          programDay: programDay,
          programName: selected.programName,
          entries: selected.entries,
        ),
      ),
    );
    if (!mounted) return;
    ref.invalidate(selectedWorkoutStateProvider);
    ref.invalidate(selectedWorkoutCompletionProvider);
    ref.invalidate(weekWorkoutCompletionProvider);
  }

  @override
  Widget build(BuildContext context) {
    final index = ref.watch(selectedTabProvider);
    final select = ref.read(selectedTabProvider.notifier).select;

    return Scaffold(
      extendBody: true,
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

    return Material(
      color: scheme.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NavigationTokens.pillRadius),
      ),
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
              color: selected ? scheme.secondaryContainer : Colors.transparent,
              borderRadius: BorderRadius.circular(NavigationTokens.itemRadius),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  selected ? selectedIcon : icon,
                  size: NavigationTokens.iconSize,
                  color: selected
                      ? scheme.onSecondaryContainer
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
                              color: scheme.onSecondaryContainer,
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
        child: SizedBox(
          width: NavigationTokens.coachDiameter,
          height: NavigationTokens.coachDiameter,
          child: Material(
            color: selected ? scheme.primary : scheme.primaryContainer,
            shape: CircleBorder(
              side: BorderSide(
                color: selected ? Colors.transparent : scheme.outlineVariant,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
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
