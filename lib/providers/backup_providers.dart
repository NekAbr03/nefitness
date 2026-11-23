import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/cloud_backup_file.dart';
import '../data/models/enums.dart';
import '../data/models/saf_folder.dart';
import '../data/services/cloud_backup_service.dart';
import '../data/services/cloud_credentials_store.dart';
import '../data/services/saf_folder_service.dart';
import '../data/services/webdav_client.dart';
import 'app_providers.dart';
import 'calendar_providers.dart';
import 'chat_providers.dart';
import 'dashboard_providers.dart';
import 'food_providers.dart';
import 'memory_providers.dart';
import 'schedule_providers.dart';
import 'settings_providers.dart';
import 'workout_providers.dart';

final cloudCredentialsProvider = Provider<CloudCredentialsStore>(
  (ref) => CloudCredentialsStore(),
);

final safFolderServiceProvider = Provider<SafFolderService>((ref) {
  return SafFolderService();
});

final folderLocationProvider = FutureProvider<SafFolder?>((ref) {
  return ref.watch(cloudCredentialsProvider).readFolder();
});

final webDavCredentialsProvider = FutureProvider<WebDavCredentials>((ref) {
  return ref.watch(cloudCredentialsProvider).readWebDav();
});

final encryptionPasswordProvider = FutureProvider<String?>((ref) {
  return ref.watch(cloudCredentialsProvider).readBackupPassword();
});

final cloudBackupServiceProvider = Provider<CloudBackupService>((ref) {
  return CloudBackupService(
    ref.watch(appDatabaseProvider),
    credentials: ref.watch(cloudCredentialsProvider),
    safFolder: ref.watch(safFolderServiceProvider),
  );
});

/// Список файлов в выбранном облаке. Ошибки не ломают экран настроек.
final backupFilesProvider = FutureProvider<List<CloudBackupFile>>((ref) async {
  final settings = await ref.watch(settingsControllerProvider.future);
  if (settings.backupProvider == BackupProvider.none) return const [];
  try {
    return await ref
        .watch(cloudBackupServiceProvider)
        .list(settings.backupProvider);
  } catch (_) {
    return const [];
  }
});

final backupActionsProvider = Provider<BackupActions>(BackupActions.new);

class BackupActions {
  BackupActions(this._ref);

  final Ref _ref;

  CloudCredentialsStore get _credentials => _ref.read(cloudCredentialsProvider);

  Future<void> saveWebDav(WebDavCredentials credentials) async {
    await _credentials.saveWebDav(credentials);
    _refreshCredentials();
  }

  Future<void> testWebDav(WebDavCredentials credentials) async {
    final client = WebDavClientFactory.create(credentials);
    await client.test();
    client.close();
  }

  Future<void> clearWebDav() async {
    await _credentials.clearWebDav();
    _refreshCredentials();
  }

  Future<void> setProvider(BackupProvider provider) async {
    await _ref
        .read(settingsControllerProvider.notifier)
        .updateWith((settings) => settings.copyWith(backupProvider: provider));
    _refreshFiles();
  }

  Future<void> setAuto(bool enabled) async {
    await _ref
        .read(settingsControllerProvider.notifier)
        .updateWith((settings) => settings.copyWith(backupAuto: enabled));
  }

  Future<void> setKeep(int keep) async {
    await _ref
        .read(settingsControllerProvider.notifier)
        .updateWith(
          (settings) =>
              settings.copyWith(backupKeep: keep.clamp(1, 50).toInt()),
        );
  }

  Future<void> saveEncryptionPassword(String? password) async {
    await _credentials.saveBackupPassword(password);
    _ref.invalidate(encryptionPasswordProvider);
  }

  Future<String?> pickFolder() async {
    final folder = await _ref.read(safFolderServiceProvider).pickFolder();
    if (folder == null) return null;
    await _credentials.saveFolder(folder);
    await setProvider(BackupProvider.folder);
    _ref.invalidate(folderLocationProvider);
    _ref.invalidate(backupFilesProvider);
    return folder.name;
  }

  Future<void> disconnectFolder() async {
    await _credentials.clearFolder();
    final settings = await _ref.read(settingsControllerProvider.future);
    if (settings.backupProvider == BackupProvider.folder) {
      await setProvider(BackupProvider.none);
    }
    _ref.invalidate(folderLocationProvider);
    _ref.invalidate(backupFilesProvider);
  }

  Future<String> uploadNow() async {
    final settings = await _ref.read(settingsControllerProvider.future);
    final name = await _ref
        .read(cloudBackupServiceProvider)
        .uploadNow(settings.backupProvider);
    _refreshFiles();
    _ref.invalidate(settingsControllerProvider);
    return name;
  }

  /// Восстанавливает бэкап и обновляет все экраны, которые читают базу.
  Future<void> restore(CloudBackupFile file, {String? password}) async {
    final settings = await _ref.read(settingsControllerProvider.future);
    await _ref
        .read(cloudBackupServiceProvider)
        .restore(settings.backupProvider, file, password: password);
    _invalidateAfterRestore();
  }

  void _invalidateAfterRestore() {
    _ref.invalidate(settingsControllerProvider);
    _ref.invalidate(profileControllerProvider);
    _ref.invalidate(dashboardProvider);
    _ref.invalidate(todayEntriesProvider);
    _ref.invalidate(quickProductsProvider);
    _ref.invalidate(workoutPlanProvider);
    _ref.invalidate(workoutWeekProvider);
    _ref.invalidate(workoutProgramsProvider);
    _ref.invalidate(exerciseCatalogProvider);
    _ref.invalidate(chatControllerProvider);
    _ref.invalidate(scheduleForDayProvider);
    _ref.invalidate(scheduleUpcomingProvider);
    _ref.invalidate(selectedCoachNoteProvider);
    _ref.invalidate(selectedOverrideProvider);
    _ref.invalidate(databaseStatsProvider);
    _ref.invalidate(coachMemoryProvider);
    _ref.invalidate(calendarSyncProvider);
    _ref.invalidate(calendarEventsProvider);
    _ref.invalidate(backupFilesProvider);
  }

  void _refreshCredentials() {
    _ref.invalidate(webDavCredentialsProvider);
    _ref.invalidate(encryptionPasswordProvider);
    _ref.invalidate(backupFilesProvider);
  }

  void _refreshFiles() {
    _ref.invalidate(backupFilesProvider);
    _ref.invalidate(databaseStatsProvider);
  }
}

/// Небольшая обёртка, чтобы не дублировать проверку реквизитов.
class WebDavClientFactory {
  const WebDavClientFactory._();

  static WebDavClient create(WebDavCredentials credentials) {
    if (!credentials.isComplete) {
      throw const CloudBackupException('Заполните URL, логин и пароль WebDAV');
    }
    return WebDavClient(
      baseUrl: credentials.url,
      username: credentials.username,
      password: credentials.password,
    );
  }
}
