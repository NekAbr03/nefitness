import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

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
  const ChatState({required this.messages, this.sending = false, this.error});

  final List<ChatMessage> messages;
  final bool sending;
  final String? error;

  ChatState copyWith({
    List<ChatMessage>? messages,
    bool? sending,
    String? error,
    bool clearError = false,
  }) {
    return ChatState(
      messages: messages ?? this.messages,
      sending: sending ?? this.sending,
      error: clearError ? null : error ?? this.error,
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
      trimmed = 'Что на фото?';
    }

    final current = state.asData?.value;
    if (current == null || current.sending) return;

    final userMessage = await ref
        .read(appDatabaseProvider)
        .chat
        .insert(
          ChatMessage(
            role: ChatRole.user,
            content: trimmed,
            createdAt: DateTime.now(),
          ),
        );

    final withUser = [...current.messages, userMessage];
    state = AsyncData(ChatState(messages: withUser, sending: true));
    await _request(withUser, imageBytes: imageBytes);
  }

  /// Повторяет последний запрос без дублирования сообщения пользователя.
  Future<void> retry() async {
    final current = state.asData?.value;
    if (current == null || current.sending || current.error == null) return;
    state = AsyncData(ChatState(messages: current.messages, sending: true));
    await _request(current.messages);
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

      // Свежие шаги/сон за сегодня перед сборкой контекста.
      try {
        await ref.read(healthSyncProvider.future);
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
    state = const AsyncData(ChatState(messages: []));
  }
}
