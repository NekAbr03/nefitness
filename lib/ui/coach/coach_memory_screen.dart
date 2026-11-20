import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/coach_memory.dart';
import '../../providers/memory_providers.dart';
import '../common/format.dart';

/// Управление долговременной памятью тренера.
///
/// Пользователь видит каждый сохранённый факт, может исправить его, удалить
/// один факт или очистить всю память. Это же экран объясняет дневной сброс
/// контекста: история прошлых дней не уходит провайдеру.
class CoachMemoryScreen extends ConsumerWidget {
  const CoachMemoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final memories = ref.watch(coachMemoryProvider);
    final items = memories.asData?.value ?? const <CoachMemory>[];
    final sorted = [...items]
      ..sort((a, b) {
        final byCategory = a.category.index.compareTo(b.category.index);
        if (byCategory != 0) return byCategory;
        return b.updatedAt.compareTo(a.updatedAt);
      });

    return Scaffold(
      appBar: AppBar(
        title: const Text('Память тренера'),
        actions: [
          if (sorted.isNotEmpty)
            IconButton(
              tooltip: 'Очистить всю память',
              onPressed: () => _clearAll(context, ref, sorted.length),
              icon: const Icon(Icons.delete_sweep_outlined),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Добавить факт'),
      ),
      body: memories.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 40),
                const SizedBox(height: 12),
                Text(
                  'Не удалось прочитать память: $error',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => ref.invalidate(coachMemoryProvider),
                  child: const Text('Повторить'),
                ),
              ],
            ),
          ),
        ),
        data: (value) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
          children: [
            _MemoryIntro(items: value),
            const SizedBox(height: 12),
            if (sorted.isEmpty)
              const _EmptyMemory()
            else
              for (final memory in sorted)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _MemoryCard(
                    memory: memory,
                    onEdit: () => _openEditor(context, ref, initial: memory),
                    onDelete: () => _delete(context, ref, memory),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Future<void> _openEditor(
    BuildContext context,
    WidgetRef ref, {
    CoachMemory? initial,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _MemoryEditorSheet(initial: initial),
    );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    CoachMemory memory,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Удалить факт?'),
        content: Text(
          'Тренер больше не будет учитывать «${memory.title}». '
          'Остальная память и история чата останутся.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(coachMemoryActionsProvider).delete(memory);
  }

  Future<void> _clearAll(BuildContext context, WidgetRef ref, int count) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Очистить всю память?'),
        content: Text(
          'Будут удалены все $count фактов о вас. История чата, питание, '
          'замеры и тренировки останутся на месте.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Очистить всё'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(coachMemoryActionsProvider).clear();
  }
}

class _MemoryIntro extends StatelessWidget {
  const _MemoryIntro({required this.items});

  final List<CoachMemory> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chars = items.fold<int>(0, (sum, item) => sum + item.value.length);
    final kb = chars / 1024;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.psychology_alt_outlined,
                  color: theme.colorScheme.primary,
                  size: 26,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Что тренер помнит о вас',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Факты хранятся только в локальной базе на телефоне. Раз в день '
              'контекст чата начинается заново: провайдеру уходят сегодняшние '
              'сообщения и эта память, а не вся переписка. Так важное не '
              'теряется, а токены не тратятся на старые диалоги.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.memory, size: 16),
                  label: Text('${items.length} / ${CoachMemory.maxEntries}'),
                ),
                Chip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.straighten, size: 16),
                  label: Text('≈ ${kb.toStringAsFixed(1)} КБ текста'),
                ),
                const Chip(
                  visualDensity: VisualDensity.compact,
                  avatar: Icon(Icons.lock_outline, size: 16),
                  label: Text('офлайн'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyMemory extends StatelessWidget {
  const _EmptyMemory();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 28, 18, 28),
        child: Column(
          children: [
            Icon(
              Icons.auto_awesome_outlined,
              size: 36,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              'Пока пусто',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Тренер сам сохранит важное из разговора: ограничения, вкусы, '
              'график, инвентарь и цели. Можно добавить факт вручную — он '
              'сразу попадёт в контекст.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MemoryCard extends StatelessWidget {
  const _MemoryCard({
    required this.memory,
    required this.onEdit,
    required this.onDelete,
  });

  final CoachMemory memory;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            memory.category.label,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSecondaryContainer,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            memory.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      memory.value,
                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.35),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${formatShortDay(memory.updatedAt)}, '
                      '${formatClock(memory.updatedAt)} · ${memory.source == 'user' ? 'добавлено вручную' : 'запомнил тренер'}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Действия с фактом',
                onSelected: (value) {
                  if (value == 'edit') {
                    onEdit();
                  } else if (value == 'delete') {
                    onDelete();
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'edit', child: Text('Изменить')),
                  PopupMenuItem(value: 'delete', child: Text('Удалить')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MemoryEditorSheet extends ConsumerStatefulWidget {
  const _MemoryEditorSheet({this.initial});

  final CoachMemory? initial;

  @override
  ConsumerState<_MemoryEditorSheet> createState() => _MemoryEditorSheetState();
}

class _MemoryEditorSheetState extends ConsumerState<_MemoryEditorSheet> {
  late final TextEditingController _key;
  late final TextEditingController _value;
  late CoachMemoryCategory _category;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _key = TextEditingController(text: initial?.key ?? '');
    _value = TextEditingController(text: initial?.value ?? '');
    _category = initial?.category ?? CoachMemoryCategory.life;
  }

  @override
  void dispose() {
    _key.dispose();
    _value.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final key = CoachMemory.normalizeKey(_key.text);
    final value = _value.text.trim();
    if (key.isEmpty) {
      setState(() => _error = 'Укажите тему факта');
      return;
    }
    if (value.isEmpty) {
      setState(() => _error = 'Напишите, что запомнить');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final actions = ref.read(coachMemoryActionsProvider);
      final initial = widget.initial;
      if (initial == null) {
        await actions.save(
          key: key,
          category: _category,
          value: value,
          source: 'user',
        );
      } else {
        await actions.update(
          initial,
          key: key,
          category: _category,
          value: value,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Не удалось сохранить: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + keyboard),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.initial == null ? 'Новый факт' : 'Изменить факт',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Одинаковая тема перезаписывает старый факт — дубли не копятся.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _key,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Тема',
                  hintText: 'колено, работа, нелюбимая еда',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<CoachMemoryCategory>(
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Категория'),
                items: [
                  for (final category in CoachMemoryCategory.values)
                    DropdownMenuItem(
                      value: category,
                      child: Text(category.label),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _category = value);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _value,
                minLines: 3,
                maxLines: 8,
                maxLength: CoachMemory.maxValueLength,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Что запомнить',
                  alignLabelWithHint: true,
                  hintText: 'Беречь колено: без прыжков и глубоких приседаний.',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 4),
                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ],
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check, size: 20),
                label: Text(_saving ? 'Сохраняем…' : 'Сохранить'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
