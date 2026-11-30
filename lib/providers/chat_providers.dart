import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/day_key.dart';
import '../data/models/chat_message.dart';
import '../data/models/enums.dart';
import '../data/services/ai_food_parser.dart';
import '../data/services/coach_context.dart';
import '../data/services/coach_tools.dart';
import 'app_providers.dart';
import 'calendar_providers.dart';
import 'dashboard_providers.dart';
import 'food_providers.dart';
import 'memory_providers.dart';
import 'settings_providers.dart';

/// Состояние чата: история, индикатор отправки и последняя ошибка.
class ChatState {
  const ChatState({
    required this.messages,
    this.sending = false,
    this.error,
    this.streamingText,
  });

  final List<ChatMessage> messages;
  final bool sending;
  final String? error;

  /// Текст, который модель уже прислала, но который ещё не сохранён в SQLite.
  final String? streamingText;

  static const Object _unset = Object();

  ChatState copyWith({
    List<ChatMessage>? messages,
    bool? sending,
    String? error,
    bool clearError = false,
    Object? streamingText = _unset,
  }) {
    return ChatState(
      messages: messages ?? this.messages,
      sending: sending ?? this.sending,
      error: clearError ? null : error ?? this.error,
      streamingText: identical(streamingText, _unset)
          ? this.streamingText
          : streamingText as String?,
    );
  }
}

final chatControllerProvider = AsyncNotifierProvider<ChatController, ChatState>(
  ChatController.new,
);

class ChatController extends AsyncNotifier<ChatState> {
  @override
  Future<ChatState> build() async {
    final messages = await ref.watch(appDatabaseProvider).chat.recent();
    return ChatState(messages: messages);
  }

  Future<void> send(String text, {Uint8List? imageBytes}) async {
    var trimmed = text.trim();
    if (trimmed.isEmpty) {
      if (imageBytes == null) return;
      trimmed = 'Фото';
    }

    final current = state.asData?.value;
    if (current == null || current.sending) return;

    final imagePath = imageBytes == null
        ? null
        : await _saveChatImage(imageBytes);

    final userMessage = await ref
        .read(appDatabaseProvider)
        .chat
        .insert(
          ChatMessage(
            role: ChatRole.user,
            content: trimmed,
            imagePath: imagePath,
            createdAt: DateTime.now(),
          ),
        );

    final withUser = [...current.messages, userMessage];
    state = AsyncData(
      ChatState(messages: withUser, sending: true, streamingText: ''),
    );
    await _request(withUser, imageBytes: imageBytes);
  }

  /// Повторяет последний запрос без дублирования сообщения пользователя.
  Future<void> retry() async {
    final current = state.asData?.value;
    if (current == null || current.sending || current.error == null) return;
    state = AsyncData(current.copyWith(sending: true, streamingText: ''));
    await _request(
      current.messages,
      imageBytes: await _lastUserImage(current.messages),
    );
  }

  Future<String?> _saveChatImage(Uint8List bytes) async {
    try {
      final root = await getApplicationSupportDirectory();
      final directory = Directory(p.join(root.path, 'chat_images'));
      await directory.create(recursive: true);
      final file = File(
        p.join(directory.path, '${DateTime.now().microsecondsSinceEpoch}.jpg'),
      );
      await file.writeAsBytes(bytes, flush: true);
      await _pruneChatImages(directory);
      return file.path;
    } catch (_) {
      return null;
    }
  }

  /// Держит папку фото чата в разумных рамках: не больше 300 файлов и 150 МБ.
  Future<void> _pruneChatImages(Directory directory) async {
    final files = <File>[];
    for (final entity in directory.listSync()) {
      if (entity is File && entity.path.endsWith('.jpg')) files.add(entity);
    }
    files.sort(
      (a, b) => a.statSync().modified.compareTo(b.statSync().modified),
    );
    var totalBytes = files.fold<int>(0, (sum, file) => sum + file.lengthSync());
    while (files.isNotEmpty &&
        (files.length > 300 || totalBytes > 150 * 1024 * 1024)) {
      final oldest = files.removeAt(0);
      totalBytes -= oldest.lengthSync();
      try {
        await oldest.delete();
      } catch (_) {
        // Файл уже удалён — просто идём дальше.
      }
    }
  }

  Future<Uint8List?> _lastUserImage(List<ChatMessage> messages) async {
    for (final message in messages.reversed) {
      if (!message.isUser) continue;
      final path = message.imagePath;
      if (path == null) return null;
      try {
        return await File(path).readAsBytes();
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  Future<void> _request(
    List<ChatMessage> history, {
    Uint8List? imageBytes,
  }) async {
    final database = ref.read(appDatabaseProvider);

    try {
      final settings = await ref.read(settingsControllerProvider.future);
      final apiKey = await ref.read(apiKeyControllerProvider.future);

      if (!settings.isProviderConfigured) {
        throw AiParserException('Заполните Base URL и Model ID в настройках.');
      }
      if (apiKey == null || apiKey.isEmpty) {
        throw AiParserException('Добавьте API-ключ в настройках.');
      }

      // Свежие шаги/сон за сегодня перед сборкой контекста. Синхронизируем
      // именно сегодняшний день: выбранный в дневнике день может быть прошлым.
      try {
        await ref.read(healthServiceProvider).syncDay(database, todayKey());
      } catch (_) {
        // Нет Health Connect — контекст соберётся из того, что уже есть.
      }

      // Календарь обновляем перед ответом, если он подключён.
      try {
        await ref.read(calendarSyncProvider.future);
      } catch (_) {
        // Календарь опционален: чат продолжает работать без него.
      }

      final context = await CoachContextBuilder(database).build();
      // Дневной сброс: вчерашние сообщения остаются в локальной истории, но
      // провайдеру не отправляются. Долговременные факты живут в памяти.
      final todayMessages = await database.chat.since(dayStart(todayKey()));
      final trimmedHistory = todayMessages.length > 12
          ? todayMessages.sublist(todayMessages.length - 12)
          : todayMessages;

      final toolbox = CoachToolbox(database);
      final reply = await ref
          .read(aiFoodParserProvider)
          .coachChat(
            settings: settings,
            apiKey: apiKey,
            context: context,
            history: trimmedHistory,
            imageBytes: imageBytes,
            executeTool: toolbox.run,
            onPartialReply: (text) {
              final current = state.asData?.value;
              if (current == null || !current.sending) return;
              state = AsyncData(current.copyWith(streamingText: text));
            },
          );

      final assistant = await database.chat.insert(
        ChatMessage(
          role: ChatRole.assistant,
          content: reply.text,
          actions: reply.actions,
          createdAt: DateTime.now(),
        ),
      );

      ref.invalidate(coachMemoryProvider);
      ref.invalidate(databaseStatsProvider);
      state = AsyncData(ChatState(messages: [...history, assistant]));
    } on AiParserException catch (error) {
      state = AsyncData(ChatState(messages: history, error: error.message));
    } catch (error) {
      state = AsyncData(
        ChatState(messages: history, error: 'Не удалось ответить: $error'),
      );
    }
  }

  Future<void> markApplied(int messageId) async {
    final current = state.asData?.value;
    if (current == null) return;
    await ref.read(appDatabaseProvider).chat.markActionsApplied(messageId);
    state = AsyncData(
      ChatState(
        messages: [
          for (final message in current.messages)
            message.id == messageId
                ? message.copyWith(actionsApplied: true)
                : message,
        ],
      ),
    );
  }

  Future<void> clear() async {
    await ref.read(appDatabaseProvider).chat.clear();
    try {
      final root = await getApplicationSupportDirectory();
      final directory = Directory(p.join(root.path, 'chat_images'));
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    } catch (_) {
      // Фото могли уже удалить вручную — это не мешает очистить чат.
    }
    state = const AsyncData(ChatState(messages: []));
  }
}
