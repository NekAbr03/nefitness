import 'package:flutter/foundation.dart';

/// Папка, выбранная через Android Storage Access Framework.
@immutable
class SafFolder {
  const SafFolder({required this.uri, required this.name});

  final String uri;
  final String name;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SafFolder && other.uri == uri && other.name == name;

  @override
  int get hashCode => Object.hash(uri, name);
}
