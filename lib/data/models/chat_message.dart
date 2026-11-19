import 'package:flutter/foundation.dart';

import 'enums.dart';
import 'map_codec.dart';

/// Сообщение локального чата с ИИ-тренером.
///
/// История не уходит на сервер: в запрос попадает только контекст и последние
/// сообщения, а хранится всё в SQLite на устройстве.
@immutable
class ChatMessage {
  const ChatMessage({
    this.id,
    required this.role,
    required this.content,
    required this.createdAt,
  });

  final int? id;
  final ChatRole role;
  final String content;
  final DateTime createdAt;

  bool get isUser => role == ChatRole.user;

  ChatMessage copyWith({
    int? id,
    ChatRole? role,
    String? content,
    DateTime? createdAt,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      role: role ?? this.role,
      content: content ?? this.content,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap({bool includeId = false}) => {
    if (includeId && id != null) 'id': id,
    'role': role.code,
    'content': content,
    'created_at': dateToMs(createdAt),
  };

  factory ChatMessage.fromMap(Map<String, Object?> map) {
    return ChatMessage(
      id: intOrNull(map['id']),
      role: ChatRole.fromCode(stringOrNull(map['role'])),
      content: stringOrNull(map['content']) ?? '',
      createdAt: dateFrom(map['created_at']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChatMessage &&
          other.id == id &&
          other.role == role &&
          other.content == content &&
          other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(id, role, content, createdAt);
}
