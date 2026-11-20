import 'package:flutter/services.dart';

import '../models/cloud_backup_file.dart';
import '../models/saf_folder.dart';

class SafException implements Exception {
  const SafException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Бэкапы в папке, выбранной системным SAF-picker.
///
/// Не требует доступа ко всем файлам: приложение видит только выбранную
/// пользователем папку и созданные им файлы.
class SafFolderService {
  SafFolderService({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('nefitness/saf');

  final MethodChannel _channel;

  Future<SafFolder?> pickFolder() async {
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'pickFolder',
      );
      if (raw == null) return null;
      return SafFolder(
        uri: raw['uri']?.toString() ?? '',
        name: raw['name']?.toString() ?? 'Папка',
      );
    } on PlatformException catch (error) {
      throw SafException(error.message ?? 'Не удалось выбрать папку');
    } on MissingPluginException {
      throw const SafException('Выбор папки доступен только на Android');
    }
  }

  Future<List<CloudBackupFile>> list(String folderUri) async {
    try {
      final raw = await _channel.invokeListMethod<Object?>('listFiles', {
        'uri': folderUri,
      });
      if (raw == null) return const [];
      return raw
          .whereType<Map>()
          .map((item) {
            final map = item.cast<Object?, Object?>();
            final modifiedMs = (map['modified'] as num?)?.toInt() ?? 0;
            return CloudBackupFile(
              remoteId: map['uri']?.toString(),
              name: map['name']?.toString() ?? 'backup',
              size: (map['size'] as num?)?.toInt() ?? 0,
              modified: modifiedMs > 0
                  ? DateTime.fromMillisecondsSinceEpoch(modifiedMs)
                  : null,
            );
          })
          .toList(growable: false);
    } on PlatformException catch (error) {
      throw SafException(error.message ?? 'Не удалось прочитать папку');
    } on MissingPluginException {
      throw const SafException('Папка доступна только на Android');
    }
  }

  Future<CloudBackupFile> write(
    String folderUri,
    String name,
    Uint8List bytes,
  ) async {
    try {
      final raw = await _channel.invokeMethod<String>('writeFile', {
        'uri': folderUri,
        'name': name,
        'bytes': bytes,
      });
      if (raw == null || raw.isEmpty) {
        throw const SafException('Папка не вернула адрес файла');
      }
      return CloudBackupFile(
        remoteId: raw,
        name: name,
        size: bytes.length,
        modified: DateTime.now(),
      );
    } on PlatformException catch (error) {
      throw SafException(error.message ?? 'Не удалось записать бэкап');
    } on MissingPluginException {
      throw const SafException('Папка доступна только на Android');
    }
  }

  Future<Uint8List> read(CloudBackupFile file) async {
    final uri = file.remoteId;
    if (uri == null || uri.isEmpty) {
      throw const SafException('У файла нет адреса в папке');
    }
    try {
      final bytes = await _channel.invokeMethod<Uint8List>('readFile', {
        'uri': uri,
      });
      if (bytes == null) throw const SafException('Файл пуст');
      return bytes;
    } on PlatformException catch (error) {
      throw SafException(error.message ?? 'Не удалось прочитать бэкап');
    } on MissingPluginException {
      throw const SafException('Папка доступна только на Android');
    }
  }

  Future<void> delete(CloudBackupFile file) async {
    final uri = file.remoteId;
    if (uri == null || uri.isEmpty) return;
    try {
      await _channel.invokeMethod<bool>('deleteFile', {'uri': uri});
    } on PlatformException catch (error) {
      throw SafException(error.message ?? 'Не удалось удалить старый бэкап');
    }
  }
}
