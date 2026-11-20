import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app.dart';
import 'data/db/app_database.dart';
import 'data/services/cloud_backup_service.dart';
import 'data/services/training_notification_service.dart';
import 'providers/app_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
      statusBarColor: Colors.transparent,
    ),
  );
  await initializeDateFormatting('ru');
  try {
    await TrainingNotifications.instance.initialize();
  } catch (error) {
    debugPrint('Уведомления недоступны: $error');
  }

  try {
    final database = await AppDatabase.open();
    runApp(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(database)],
        child: const RecompApp(),
      ),
    );
    unawaited(CloudBackupService(database).autoBackupIfDue());
  } catch (error, stackTrace) {
    debugPrint('Не удалось открыть локальную базу: $error\n$stackTrace');
    runApp(BootstrapFailureApp(error: error));
  }
}
