import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/models/enums.dart';
import 'providers/settings_providers.dart';
import 'providers/theme_providers.dart';
import 'ui/shell/home_shell.dart';
import 'ui/theme/app_theme.dart';

/// Корневое приложение: тема из обоев (Material You), вкладки.
class RecompApp extends ConsumerWidget {
  const RecompApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider);
    final preference =
        settings.asData?.value.themePreference ?? AppThemePreference.system;
    final seed = ref.watch(wallpaperSeedProvider).asData?.value;

    final lightScheme = seed == null
        ? null
        : ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.light);
    final darkScheme = seed == null
        ? null
        : ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark);

    return MaterialApp(
      title: 'neFitness',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(lightScheme),
      darkTheme: AppTheme.dark(darkScheme),
      themeMode: themeModeFor(preference),
      home: const HomeShell(),
    );
  }
}

/// Экран на случай, если SQLite не открылась (повреждённый файл, нет места).
class BootstrapFailureApp extends StatelessWidget {
  const BootstrapFailureApp({super.key, required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'neFitness',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: Builder(
        builder: (context) {
          final theme = Theme.of(context);
          return Scaffold(
            appBar: AppBar(title: const Text('neFitness')),
            body: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.storage_outlined,
                      size: 44,
                      color: theme.colorScheme.error,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Не удалось открыть локальную базу',
                      style: theme.textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Перезапустите приложение. Если ошибка повторяется — '
                      'освободите место на устройстве или восстановите базу '
                      'из JSON-бэкапа.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    SelectableText(
                      '$error',
                      style: theme.textTheme.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
