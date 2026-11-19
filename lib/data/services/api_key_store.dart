import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// API-ключ провайдера живёт только в защищённом хранилище Android
/// (AES-GCM + ключ в KeyStore) и никогда не попадает в SQLite, JSON-бэкап
/// или логи.
class ApiKeyStore {
  ApiKeyStore({FlutterSecureStorage? storage})
    : _storage =
          storage ?? const FlutterSecureStorage(aOptions: AndroidOptions());

  static const String _key = 'ai_api_key';

  final FlutterSecureStorage _storage;

  Future<String?> read() async {
    final value = await _storage.read(key: _key);
    if (value == null || value.trim().isEmpty) return null;
    return value.trim();
  }

  Future<void> write(String apiKey) async {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      await delete();
      return;
    }
    await _storage.write(key: _key, value: trimmed);
  }

  Future<void> delete() => _storage.delete(key: _key);
}
