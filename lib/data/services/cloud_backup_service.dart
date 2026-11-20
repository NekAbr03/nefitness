import 'dart:convert';
import 'dart:typed_data';

import '../models/cloud_backup_file.dart';
import '../models/enums.dart';
import '../db/app_database.dart';
import 'backup_cipher.dart';
import 'backup_service.dart';
import 'cloud_credentials_store.dart';
import 'saf_folder_service.dart';
import 'webdav_client.dart';

class CloudBackupException implements Exception {
  const CloudBackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Облачные бэкапы: экспорт локальной базы, шифрование, WebDAV и SAF-папка.
///
/// SAF-папка может быть Google Drive, Downloads, SD-картой или Nextcloud:
/// приложение не получает доступ ко всем файлам.
class CloudBackupService {
  CloudBackupService(
    this._db, {
    CloudCredentialsStore? credentials,
    BackupCipher cipher = const BackupCipher(),
    SafFolderService? safFolder,
  }) : _credentials = credentials ?? CloudCredentialsStore(),
       _cipher = cipher,
       _saf = safFolder ?? SafFolderService();

  final AppDatabase _db;
  final CloudCredentialsStore _credentials;
  final BackupCipher _cipher;
  final SafFolderService _saf;

  Future<List<CloudBackupFile>> list(BackupProvider provider) async {
    if (provider == BackupProvider.webdav) {
      return (await _webdav()).list();
    }
    if (provider == BackupProvider.folder) {
      final folder = await _credentials.readFolder();
      if (folder == null) return const [];
      return _saf.list(folder.uri);
    }
    return const [];
  }

  Future<String> uploadNow(BackupProvider provider, {DateTime? now}) async {
    if (provider == BackupProvider.none) {
      throw const CloudBackupException('Сначала выберите облако для бэкапа');
    }
    final settings = await _db.settings.getOrCreate();
    final stamp = _formatStamp(now ?? DateTime.now());
    final backup = await BackupService(_db).exportJson();
    final password = await _credentials.readBackupPassword();

    late final Uint8List bytes;
    late final String name;
    if (password != null && password.isNotEmpty) {
      bytes = await _cipher.encrypt(backup, password);
      name = 'nefitness-backup-$stamp.nefbackup';
    } else {
      bytes = Uint8List.fromList(
        utf8.encode(const JsonEncoder.withIndent('  ').convert(backup)),
      );
      name = 'nefitness-backup-$stamp.json';
    }

    if (provider == BackupProvider.webdav) {
      final client = await _webdav();
      await client.upload(name, bytes);
      await _prune(client, settings.backupKeep);
    } else if (provider == BackupProvider.folder) {
      final folder = await _credentials.readFolder();
      if (folder == null) {
        throw const CloudBackupException(
          'Сначала выберите папку для бэкапов в настройках',
        );
      }
      await _saf.write(folder.uri, name, bytes);
      await _pruneFolder(folder.uri, settings.backupKeep);
    } else {
      throw const CloudBackupException('Неизвестный провайдер бэкапа');
    }

    await _db.settings.save(
      settings.copyWith(
        backupProvider: provider,
        backupLastAt: now ?? DateTime.now(),
        updatedAt: now ?? DateTime.now(),
      ),
    );
    return name;
  }

  /// Скачивает и применяет бэкап. Если файл зашифрован, [password] обязателен
  /// либо берётся сохранённый пароль из Keystore.
  Future<void> restore(
    BackupProvider provider,
    CloudBackupFile file, {
    String? password,
  }) async {
    late final Uint8List bytes;
    if (provider == BackupProvider.webdav) {
      final client = await _webdav();
      bytes = await client.download(file.name);
    } else if (provider == BackupProvider.folder) {
      bytes = await _saf.read(file);
    } else {
      throw const CloudBackupException('Облако не выбрано');
    }

    Map<String, dynamic> payload;
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map<String, dynamic>) {
      throw const CloudBackupException('Файл бэкапа повреждён');
    }
    if (BackupCipher.isEnvelope(decoded)) {
      final secret = password ?? await _credentials.readBackupPassword();
      if (secret == null || secret.isEmpty) {
        throw const BackupCipherException(
          'Бэкап зашифрован. Введите пароль, который задавали при загрузке.',
        );
      }
      payload = await _cipher.decrypt(bytes, secret);
    } else {
      payload = decoded;
    }

    await BackupService(_db).importJson(payload);
  }

  /// Автобэкап раз в сутки. Ошибки намеренно не пробрасываются в UI.
  Future<String?> autoBackupIfDue({DateTime? now}) async {
    final settings = await _db.settings.getOrCreate();
    if (!settings.backupAuto ||
        settings.backupProvider == BackupProvider.none) {
      return null;
    }
    final stamp = now ?? DateTime.now();
    final last = settings.backupLastAt;
    if (last != null && stamp.difference(last) < const Duration(hours: 20)) {
      return null;
    }
    try {
      return await uploadNow(settings.backupProvider, now: stamp);
    } catch (_) {
      return null;
    }
  }

  Future<WebDavClient> _webdav() async {
    final credentials = await _credentials.readWebDav();
    if (!credentials.isComplete) {
      throw const CloudBackupException(
        'Заполните URL, логин и пароль WebDAV в настройках бэкапа',
      );
    }
    return WebDavClient(
      baseUrl: credentials.url,
      username: credentials.username,
      password: credentials.password,
    );
  }

  Future<void> _prune(WebDavClient client, int keep) async {
    final safeKeep = keep.clamp(1, 50).toInt();
    try {
      final files = await client.list();
      final older = files.skip(safeKeep);
      for (final file in older) {
        try {
          await client.delete(file.name);
        } catch (_) {
          // Не ломаем загрузку из-за неудачного удаления старого файла.
        }
      }
    } catch (_) {
      // Старые файлы можно удалить позже; свежий бэкап уже загружен.
    }
  }

  Future<void> _pruneFolder(String folderUri, int keep) async {
    final safeKeep = keep.clamp(1, 50).toInt();
    try {
      final files = await _saf.list(folderUri);
      for (final file in files.skip(safeKeep)) {
        try {
          await _saf.delete(file);
        } catch (_) {
          // Не ломаем загрузку из-за неудачного удаления старого файла.
        }
      }
    } catch (_) {
      // Старые файлы можно удалить позже.
    }
  }

  String _formatStamp(DateTime value) {
    String two(int number) => number.toString().padLeft(2, '0');
    return '${value.year}${two(value.month)}${two(value.day)}-'
        '${two(value.hour)}${two(value.minute)}${two(value.second)}';
  }
}
