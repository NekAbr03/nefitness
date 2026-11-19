import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/ai_presets.dart';
import '../data/models/app_settings.dart';
import '../data/models/enums.dart';
import '../data/models/user_profile.dart';
import '../data/services/api_key_store.dart';
import 'app_providers.dart';

final apiKeyStoreProvider = Provider<ApiKeyStore>((ref) => ApiKeyStore());

/// Настройки провайдера, темы и целей. Источник правды — SQLite.
final settingsControllerProvider =
    AsyncNotifierProvider<SettingsController, AppSettings>(
      SettingsController.new,
    );

class SettingsController extends AsyncNotifier<AppSettings> {
  @override
  Future<AppSettings> build() {
    return ref.watch(appDatabaseProvider).settings.getOrCreate();
  }

  Future<void> save(AppSettings next) async {
    final stamped = next.copyWith(updatedAt: DateTime.now());
    await ref.read(appDatabaseProvider).settings.save(stamped);
    state = AsyncData(stamped);
  }

  Future<void> updateWith(
    AppSettings Function(AppSettings current) transform,
  ) async {
    final current = await future;
    await save(transform(current));
  }

  Future<void> applyPreset(AiProviderPreset preset) async {
    await updateWith((current) => current.applyPreset(preset));
  }

  Future<void> resetPresetDefaults() async {
    final current = await future;
    final defaults = AiPreset.forPreset(current.providerPreset);
    await save(
      current.copyWith(
        baseUrl: defaults.baseUrl,
        textModelId: defaults.textModelId,
        visionModelId: defaults.visionModelId,
      ),
    );
  }

  Future<void> setTheme(AppThemePreference preference) async {
    await updateWith(
      (current) => current.copyWith(themePreference: preference),
    );
  }

  Future<void> markOnboardingDone() async {
    await updateWith((current) => current.copyWith(onboardingDone: true));
  }
}

/// Профиль и цели: вес/рост/пол берутся отсюда, замеры — из `measurements`.
final profileControllerProvider =
    AsyncNotifierProvider<ProfileController, UserProfile>(
      ProfileController.new,
    );

class ProfileController extends AsyncNotifier<UserProfile> {
  @override
  Future<UserProfile> build() {
    return ref.watch(appDatabaseProvider).profile.ensure(UserProfile.initial);
  }

  Future<void> save(UserProfile profile) async {
    final stamped = profile.copyWith(updatedAt: DateTime.now());
    await ref.read(appDatabaseProvider).profile.save(stamped);
    state = AsyncData(stamped);
  }

  Future<void> updateWith(
    UserProfile Function(UserProfile current) transform,
  ) async {
    final current = await future;
    await save(transform(current));
  }
}

/// API-ключ: только в Android Keystore, не в SQLite и не в бэкапе.
final apiKeyControllerProvider =
    AsyncNotifierProvider<ApiKeyController, String?>(ApiKeyController.new);

class ApiKeyController extends AsyncNotifier<String?> {
  @override
  Future<String?> build() {
    return ref.watch(apiKeyStoreProvider).read();
  }

  Future<void> save(String apiKey) async {
    final store = ref.read(apiKeyStoreProvider);
    await store.write(apiKey);
    state = AsyncData(await store.read());
  }

  Future<void> clear() async {
    await ref.read(apiKeyStoreProvider).delete();
    state = const AsyncData(null);
  }
}
