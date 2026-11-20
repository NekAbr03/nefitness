import 'package:flutter/foundation.dart';

import 'coach_action.dart';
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
    this.actions = const [],
    this.actionsApplied = false,
    this.imagePath,
  });

  final int? id;
  final ChatRole role;
  final String content;
  final DateTime createdAt;

  /// Путь к локальному фото, прикреплённому к сообщению.
  final String? imagePath;

  /// Предложенные тренером действия (вес, расписание, программа).
  final List<CoachAction> actions;
  final bool actionsApplied;

  static const Object _unset = Object();

  bool get isUser => role == ChatRole.user;

  ChatMessage copyWith({
    int? id,
    ChatRole? role,
    String? content,
    DateTime? createdAt,
    List<CoachAction>? actions,
    bool? actionsApplied,
    Object? imagePath = _unset,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      role: role ?? this.role,
      content: content ?? this.content,
      createdAt: createdAt ?? this.createdAt,
      actions: actions ?? this.actions,
      actionsApplied: actionsApplied ?? this.actionsApplied,
      imagePath: identical(imagePath, _unset)
          ? this.imagePath
          : imagePath as String?,
    );
  }

  Map<String, Object?> toMap({bool includeId = false}) => {
    if (includeId && id != null) 'id': id,
    'role': role.code,
    'content': content,
    'actions_json': CoachAction.encodeList(actions),
    'actions_applied': actionsApplied ? 1 : 0,
    'image_path': imagePath,
    'created_at': dateToMs(createdAt),
  };

  factory ChatMessage.fromMap(Map<String, Object?> map) {
    return ChatMessage(
      id: intOrNull(map['id']),
      role: ChatRole.fromCode(stringOrNull(map['role'])),
      content: stringOrNull(map['content']) ?? '',
      createdAt: dateFrom(map['created_at']),
      actions: CoachAction.decodeList(stringOrNull(map['actions_json'])),
      actionsApplied: boolFrom(map['actions_applied']),
      imagePath: stringOrNull(map['image_path']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChatMessage &&
          other.id == id &&
          other.role == role &&
          other.content == content &&
          other.createdAt == createdAt &&
          other.actionsApplied == actionsApplied &&
          other.imagePath == imagePath &&
          listEquals(other.actions, actions);

  @override
  int get hashCode => Object.hash(
    id,
    role,
    content,
    createdAt,
    actionsApplied,
    imagePath,
    Object.hashAll(actions),
  );
}
