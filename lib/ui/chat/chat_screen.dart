import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/chat_message.dart';
import '../../data/models/coach_action.dart';
import '../../core/day_key.dart';
import '../../providers/chat_providers.dart';
import '../../providers/coach_action_providers.dart';
import '../../providers/settings_providers.dart';
import '../../providers/shell_providers.dart';
import '../common/format.dart';

/// Чат с ИИ-тренером. История и контекст остаются на устройстве.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  Uint8List? _image;

  static const List<String> _quickPrompts = [
    'Адаптируй тренировку под сегодняшний сон',
    'Разбери мой прогресс за неделю',
    'Составь план на выходные',
    'Что съесть, чтобы добрать белок?',
  ];

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToBottom({bool animate = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final target = _scroll.position.maxScrollExtent;
      if (!animate) {
        _scroll.jumpTo(target);
        return;
      }
      _scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _input.text).trim();
    final image = _image;
    if (text.isEmpty && image == null) return;
    _input.clear();
    setState(() => _image = null);
    FocusScope.of(context).unfocus();
    await ref
        .read(chatControllerProvider.notifier)
        .send(text, imageBytes: image);
    _scrollToBottom();
  }

  Future<void> _pickImage(ImageSource source) async {
    if (source == ImageSource.camera) {
      final status = await Permission.camera.request();
      if (!status.isGranted) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Нет доступа к камере')));
        }
        return;
      }
    }

    final file = await ImagePicker().pickImage(
      source: source,
      maxWidth: 2000,
      imageQuality: 90,
    );
    if (file == null) return;

    final bytes =
        await FlutterImageCompress.compressWithFile(
          file.path,
          minWidth: 1280,
          minHeight: 1280,
          quality: 72,
          format: CompressFormat.jpeg,
        ) ??
        await file.readAsBytes();

    if (!mounted) return;
    setState(() => _image = bytes);
  }

  Future<void> _showAttachSheet() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Сделать фото'),
              onTap: () => Navigator.of(context).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Выбрать из галереи'),
              onTap: () => Navigator.of(context).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source != null) {
      await _pickImage(source);
    }
  }

  void _insertEmoji(String emoji) {
    final value = _input.value;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : value.text.length;
    final end = selection.isValid ? selection.end : value.text.length;
    final text = value.text.replaceRange(start, end, emoji);
    _input.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: start + emoji.length),
    );
  }

  Future<void> _showEmojiSheet() async {
    const emojis = [
      '💪',
      '🔥',
      '😅',
      '👍',
      '🙌',
      '😴',
      '🥗',
      '🍗',
      '🏋️',
      '🧘',
      '❤️',
      '😊',
      '😄',
      '🤔',
      '👌',
      '🙏',
    ];
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          child: GridView.count(
            crossAxisCount: 8,
            shrinkWrap: true,
            children: [
              for (final emoji in emojis)
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    _insertEmoji(emoji);
                    Navigator.of(context).pop();
                  },
                  child: Center(
                    child: Text(emoji, style: const TextStyle(fontSize: 26)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _retry() async {
    await ref.read(chatControllerProvider.notifier).retry();
    _scrollToBottom();
  }

  Future<void> _clear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Очистить контекст?'),
        content: const Text(
          'История переписки удалится из локальной базы. Настройки, память '
          'тренера и данные о теле останутся.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Очистить'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(chatControllerProvider.notifier).clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final chat = ref.watch(chatControllerProvider);
    final apiKey = ref.watch(apiKeyControllerProvider);
    final settings = ref.watch(settingsControllerProvider);
    final theme = Theme.of(context);

    final key = apiKey.asData?.value;
    final providerReady =
        key != null &&
        key.isNotEmpty &&
        (settings.asData?.value.isProviderConfigured ?? false);

    ref.listen(chatControllerProvider, (previous, next) {
      final previousLength = previous?.asData?.value.messages.length ?? 0;
      final nextState = next.asData?.value;
      final nextLength = nextState?.messages.length ?? 0;
      final wasSending = previous?.asData?.value.sending ?? false;
      final streamingChanged =
          nextState?.streamingText != previous?.asData?.value.streamingText;
      if (nextLength != previousLength ||
          (nextState?.sending ?? false) != wasSending ||
          streamingChanged) {
        _scrollToBottom(animate: !streamingChanged);
      }
    });

    final state = chat.asData?.value;
    final messages = state?.messages ?? const <ChatMessage>[];
    final sending = state?.sending ?? false;

    // Плавающая навигация перекрывает низ экрана (extendBody), поэтому
    // нижний блок поднимаем на её высоту. При открытой клавиатуре навигация
    // уже перекрыта — отступаем только на клавиатуру.
    // При adjustResize окно уменьшается, а viewInsets приходит нулевым.
    // Поэтому клавиатура определяется либо по inset, либо по разнице высот
    // окна и физического дисплея (статус-бар и навбар дают не больше ~80dp).
    final media = MediaQuery.of(context);
    final view = View.of(context);
    final viewInset = MediaQueryData.fromView(view).viewInsets.bottom;
    final displayHeight = view.display.size.height / view.devicePixelRatio;
    final keyboardOpen =
        viewInset > 0 || displayHeight - media.size.height > 150;
    final bottomInset = keyboardOpen ? 8.0 : 78.0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Тренер'),
        actions: [
          IconButton(
            tooltip: 'Очистить контекст',
            onPressed: messages.isEmpty ? null : _clear,
            icon: const Icon(Icons.delete_sweep_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: chat.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stackTrace) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Не удалось открыть чат: $error'),
                ),
              ),
              data: (value) => ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                children: [
                  if (value.messages.isEmpty)
                    _IntroCard(onPromptTap: _send)
                  else ...[
                    if (value.messages.any(
                      (message) => dayKey(message.createdAt) != todayKey(),
                    ))
                      const _ContextResetBanner(),
                    for (final message in value.messages)
                      _Bubble(message: message),
                  ],
                  if (value.streamingText != null &&
                      value.streamingText!.isNotEmpty)
                    _StreamingBubble(text: value.streamingText!),
                  if (value.sending &&
                      (value.streamingText == null ||
                          value.streamingText!.isEmpty))
                    const _TypingBubble(),
                  if (value.error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: _ErrorBanner(
                        message: value.error!,
                        onRetry: sending ? null : _retry,
                      ),
                    ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
          if (!providerReady)
            _SetupBanner(
              onOpenSettings: () =>
                  ref.read(selectedTabProvider.notifier).select(4),
            ),
          Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 44,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _quickPrompts.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) => ActionChip(
                      label: Text(_quickPrompts[index]),
                      onPressed: sending
                          ? null
                          : () => _send(_quickPrompts[index]),
                    ),
                  ),
                ),
                if (_image != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.memory(
                            _image!,
                            width: 64,
                            height: 64,
                            fit: BoxFit.cover,
                            cacheWidth: 128,
                            cacheHeight: 128,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Фото прикреплено — тренер учтёт его в ответе',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Убрать фото',
                          onPressed: () => setState(() => _image = null),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(32),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              IconButton(
                                tooltip: 'Прикрепить',
                                onPressed: sending ? null : _showAttachSheet,
                                icon: const Icon(Icons.add_circle_outline),
                                color: theme.colorScheme.onSurfaceVariant,
                                iconSize: 22,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 40,
                                  minHeight: 40,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                              Expanded(
                                child: TextField(
                                  controller: _input,
                                  minLines: 1,
                                  maxLines: 4,
                                  textCapitalization:
                                      TextCapitalization.sentences,
                                  onSubmitted: (_) => _send(),
                                  decoration: InputDecoration(
                                    hintText: 'Спросите тренера',
                                    hintStyle: theme.textTheme.bodyMedium
                                        ?.copyWith(
                                          color: theme
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                    isDense: true,
                                    filled: false,
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 14,
                                    ),
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Эмодзи',
                                onPressed: sending ? null : _showEmojiSheet,
                                icon: const Icon(Icons.emoji_emotions_outlined),
                                color: theme.colorScheme.onSurfaceVariant,
                                iconSize: 22,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 40,
                                  minHeight: 40,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                              IconButton(
                                tooltip: 'Фото из галереи',
                                onPressed: sending
                                    ? null
                                    : () => _pickImage(ImageSource.gallery),
                                icon: const Icon(Icons.image_outlined),
                                color: theme.colorScheme.onSurfaceVariant,
                                iconSize: 22,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 40,
                                  minHeight: 40,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 56,
                        height: 56,
                        child: IconButton.filled(
                          tooltip: 'Отправить',
                          style: IconButton.styleFrom(
                            backgroundColor: theme.colorScheme.primary,
                            foregroundColor: theme.colorScheme.onPrimary,
                          ),
                          onPressed: sending ? null : _send,
                          icon: sending
                              ? SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: theme.colorScheme.onPrimary,
                                  ),
                                )
                              : const Icon(Icons.arrow_upward),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends ConsumerWidget {
  const _Bubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isUser = message.isUser;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.85,
        ),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        decoration: BoxDecoration(
          color: isUser ? scheme.primaryContainer : scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(isUser ? 18 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message.imagePath != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(
                  File(message.imagePath!),
                  width: 220,
                  height: 160,
                  fit: BoxFit.cover,
                  cacheWidth: 440,
                  cacheHeight: 320,
                  errorBuilder: (context, error, stackTrace) => Container(
                    width: 220,
                    height: 80,
                    alignment: Alignment.center,
                    color: scheme.surfaceContainerHighest,
                    child: Text(
                      'Фото недоступно',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (!isUser || message.content.trim() != 'Фото')
              if (isUser)
                SelectableText(
                  message.content,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onPrimaryContainer,
                    height: 1.35,
                  ),
                )
              else
                MarkdownBody(
                  data: message.content,
                  selectable: true,
                  styleSheet: _markdownStyle(theme, scheme.onSurface),
                ),
            if (!isUser && message.actions.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final action in message.actions)
                _ActionTile(
                  action: action,
                  applied: message.actionsApplied,
                  onApply: () => _applyAction(context, ref, action, message.id),
                ),
            ],
            const SizedBox(height: 4),
            Text(
              formatClock(message.createdAt),
              style: theme.textTheme.labelSmall?.copyWith(
                color:
                    (isUser
                            ? scheme.onPrimaryContainer
                            : scheme.onSurfaceVariant)
                        .withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _applyAction(
  BuildContext context,
  WidgetRef ref,
  CoachAction action,
  int? messageId,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final result = await ref
        .read(coachActionsProvider)
        .apply(action, messageId: messageId);
    messenger.showSnackBar(SnackBar(content: Text(result)));
  } catch (error) {
    messenger.showSnackBar(
      SnackBar(content: Text('Не удалось применить: $error')),
    );
  }
}

class _ActionTile extends StatefulWidget {
  const _ActionTile({
    required this.action,
    required this.applied,
    required this.onApply,
  });

  final CoachAction action;
  final bool applied;
  final Future<void> Function() onApply;

  @override
  State<_ActionTile> createState() => _ActionTileState();
}

class _ActionTileState extends State<_ActionTile> {
  bool _busy = false;

  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    await widget.onApply();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(
            widget.applied ? Icons.check_circle : Icons.auto_fix_high,
            size: 18,
            color: widget.applied ? scheme.primary : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              widget.action.label,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: widget.applied || _busy ? null : _run,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              minimumSize: const Size(0, 34),
            ),
            child: _busy
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(widget.applied ? 'Применено' : 'Применить'),
          ),
        ],
      ),
    );
  }
}

class _ContextResetBanner extends StatelessWidget {
  const _ContextResetBanner();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.history_toggle_off,
            size: 18,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Прошлые дни остались в истории на телефоне. В запрос уходят '
              'только сегодняшний диалог и память тренера; посмотреть и '
              'поправить её можно в настройках.',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StreamingBubble extends StatelessWidget {
  const _StreamingBubble({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.85,
        ),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
            bottomLeft: Radius.circular(4),
            bottomRight: Radius.circular(18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MarkdownBody(
              data: text,
              selectable: true,
              styleSheet: _markdownStyle(theme, scheme.onSurface),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.6,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'печатает…',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: scheme.primary,
              ),
            ),
            const SizedBox(width: 10),
            const Text('Тренер думает…'),
          ],
        ),
      ),
    );
  }
}

class _IntroCard extends StatelessWidget {
  const _IntroCard({required this.onPromptTap});

  final ValueChanged<String> onPromptTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.psychology_outlined,
              color: theme.colorScheme.primary,
              size: 30,
            ),
            const SizedBox(height: 10),
            Text(
              'Тренер видит ваш контекст',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Перед ответом приложение подкладывает в промпт вес и состав тела, '
              'сон за 3 дня, график смен, дневник еды и напитков за сегодня, '
              'КБЖУ и средний дефицит за неделю, последние тренировки, '
              'календарь и память. Если приложить фото, оно уходит выбранной '
              'мультимодальной модели. Всё остальное остаётся на телефоне.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Контекст чата сбрасывается каждый день: тренер опирается на '
              'сегодняшние сообщения и сохранённые факты, поэтому старые '
              'диалоги не тратят токены.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SetupBanner extends StatelessWidget {
  const _SetupBanner({required this.onOpenSettings});

  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(
            Icons.key_outlined,
            color: theme.colorScheme.onTertiaryContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Добавьте API-ключ и модель, чтобы тренер отвечал.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onTertiaryContainer,
              ),
            ),
          ),
          TextButton(onPressed: onOpenSettings, child: const Text('Настроить')),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, size: 18, color: scheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: scheme.onErrorContainer,
                fontSize: 13,
                height: 1.3,
              ),
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: scheme.onErrorContainer,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 36),
              ),
              child: const Text('Повторить'),
            ),
        ],
      ),
    );
  }
}

MarkdownStyleSheet _markdownStyle(ThemeData theme, Color textColor) {
  final base = theme.textTheme.bodyMedium?.copyWith(
    color: textColor,
    height: 1.35,
  );
  return MarkdownStyleSheet.fromTheme(theme).copyWith(
    p: base,
    pPadding: const EdgeInsets.only(bottom: 6),
    h1: theme.textTheme.titleLarge?.copyWith(
      color: textColor,
      fontWeight: FontWeight.w700,
    ),
    h2: theme.textTheme.titleMedium?.copyWith(
      color: textColor,
      fontWeight: FontWeight.w700,
    ),
    h3: theme.textTheme.titleSmall?.copyWith(
      color: textColor,
      fontWeight: FontWeight.w700,
    ),
    strong: base?.copyWith(fontWeight: FontWeight.w700),
    em: base?.copyWith(fontStyle: FontStyle.italic),
    listBullet: base,
    listBulletPadding: const EdgeInsets.only(right: 8),
    code: base?.copyWith(
      fontFamily: 'monospace',
      backgroundColor: theme.colorScheme.surfaceContainerHighest,
      fontSize: 12.5,
    ),
    codeblockDecoration: BoxDecoration(
      color: theme.colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(10),
    ),
    blockquote: base?.copyWith(color: theme.colorScheme.onSurfaceVariant),
    blockquoteDecoration: BoxDecoration(
      border: Border(
        left: BorderSide(color: theme.colorScheme.primary, width: 3),
      ),
    ),
    blockquotePadding: const EdgeInsets.only(left: 10, top: 4, bottom: 4),
    horizontalRuleDecoration: BoxDecoration(
      border: Border(top: BorderSide(color: theme.colorScheme.outlineVariant)),
    ),
  );
}
