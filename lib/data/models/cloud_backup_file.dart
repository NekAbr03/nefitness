import 'package:flutter/foundation.dart';

/// Файл бэкапа в облачном хранилище.
@immutable
class CloudBackupFile {
  const CloudBackupFile({
    this.remoteId,
    required this.name,
    required this.size,
    this.modified,
  });

  /// Идентификатор в выбранной папке (SAF document URI). Для WebDAV не нужен.
  final String? remoteId;
  final String name;
  final int size;
  final DateTime? modified;

  String get extension {
    final index = name.lastIndexOf('.');
    return index < 0 ? '' : name.substring(index).toLowerCase();
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CloudBackupFile &&
          other.remoteId == remoteId &&
          other.name == name &&
          other.size == size &&
          other.modified == modified;

  @override
  int get hashCode => Object.hash(remoteId, name, size, modified);
}
