import 'package:flutter/foundation.dart';

/// Файл бэкапа в облачном хранилище.
@immutable
class CloudBackupFile {
  const CloudBackupFile({
    required this.name,
    required this.size,
    this.modified,
  });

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
          other.name == name &&
          other.size == size &&
          other.modified == modified;

  @override
  int get hashCode => Object.hash(name, size, modified);
}
