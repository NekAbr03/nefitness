import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/saf_folder.dart';

/// Реквизиты облачных бэкапов. Хранятся только в Android Keystore,
/// не попадают в SQLite и JSON-экспорт.
class WebDavCredentials {
  const WebDavCredentials({
    this.url = '',
    this.username = '',
    this.password = '',
  });

  final String url;
  final String username;
  final String password;

  bool get isComplete =>
      url.trim().isNotEmpty &&
      username.trim().isNotEmpty &&
      password.isNotEmpty;

  bool get isConfigured => url.trim().isNotEmpty;
}

class CloudCredentialsStore {
  CloudCredentialsStore({FlutterSecureStorage? storage})
    : _storage =
          storage ?? const FlutterSecureStorage(aOptions: AndroidOptions());

  static const String _webdavUrl = 'backup_webdav_url';
  static const String _webdavUser = 'backup_webdav_user';
  static const String _webdavPassword = 'backup_webdav_password';
  static const String _backupPassword = 'backup_encryption_password';
  static const String _folderUri = 'backup_folder_uri';
  static const String _folderName = 'backup_folder_name';

  final FlutterSecureStorage _storage;

  Future<WebDavCredentials> readWebDav() async {
    return WebDavCredentials(
      url: (await _storage.read(key: _webdavUrl)) ?? '',
      username: (await _storage.read(key: _webdavUser)) ?? '',
      password: (await _storage.read(key: _webdavPassword)) ?? '',
    );
  }

  Future<void> saveWebDav(WebDavCredentials credentials) async {
    await _storage.write(key: _webdavUrl, value: credentials.url.trim());
    await _storage.write(key: _webdavUser, value: credentials.username.trim());
    await _storage.write(key: _webdavPassword, value: credentials.password);
  }

  Future<void> clearWebDav() async {
    await _storage.delete(key: _webdavUrl);
    await _storage.delete(key: _webdavUser);
    await _storage.delete(key: _webdavPassword);
  }

  Future<String?> readBackupPassword() async {
    final value = await _storage.read(key: _backupPassword);
    if (value == null || value.isEmpty) return null;
    return value;
  }

  Future<void> saveBackupPassword(String? password) async {
    if (password == null || password.isEmpty) {
      await _storage.delete(key: _backupPassword);
      return;
    }
    await _storage.write(key: _backupPassword, value: password);
  }

  Future<SafFolder?> readFolder() async {
    final uri = await _storage.read(key: _folderUri);
    if (uri == null || uri.isEmpty) return null;
    final name = await _storage.read(key: _folderName);
    return SafFolder(uri: uri, name: name ?? 'Папка');
  }

  Future<void> saveFolder(SafFolder folder) async {
    await _storage.write(key: _folderUri, value: folder.uri);
    await _storage.write(key: _folderName, value: folder.name);
  }

  Future<void> clearFolder() async {
    await _storage.delete(key: _folderUri);
    await _storage.delete(key: _folderName);
  }
}
