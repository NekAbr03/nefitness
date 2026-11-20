import 'package:sqflite/sqflite.dart';

import '../../models/chat_message.dart';
import '../tables.dart';

/// История локального чата с ИИ-тренером.
class ChatDao {
  ChatDao(this._db);

  final Database _db;

  Future<ChatMessage> insert(ChatMessage message) async {
    final id = await _db.insert(Tables.chatMessages, message.toMap());
    return message.copyWith(id: id);
  }

  /// Последние [limit] сообщений в хронологическом порядке.
  Future<List<ChatMessage>> recent({int limit = 120}) async {
    final rows = await _db.query(
      Tables.chatMessages,
      orderBy: 'created_at DESC, id DESC',
      limit: limit,
    );
    return rows.reversed.map(ChatMessage.fromMap).toList(growable: false);
  }

  /// Последние сообщения начиная с [from] — используется для дневного
  /// контекста: вчерашняя переписка не уходит провайдеру.
  Future<List<ChatMessage>> since(DateTime from, {int limit = 40}) async {
    final rows = await _db.query(
      Tables.chatMessages,
      where: 'created_at >= ?',
      whereArgs: [from.millisecondsSinceEpoch],
      orderBy: 'created_at DESC, id DESC',
      limit: limit,
    );
    return rows.reversed.map(ChatMessage.fromMap).toList(growable: false);
  }

  Future<void> clear() async {
    await _db.delete(Tables.chatMessages);
  }

  Future<int> count() async {
    final result = await _db.rawQuery(
      'SELECT COUNT(*) FROM ${Tables.chatMessages}',
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<void> markActionsApplied(int id) async {
    await _db.update(
      Tables.chatMessages,
      {'actions_applied': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
