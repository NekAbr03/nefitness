import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/ai_model_info.dart';
import '../../data/services/provider_discovery_service.dart';
import '../../providers/discovery_providers.dart';

/// Выбор модели из живого списка провайдера (`/models`).
///
/// Для фото показывает флаг «понимает изображения» и предупреждает, если
/// выбранная модель не заявлена как мультимодальная.
Future<String?> showModelPickerSheet(
  BuildContext context, {
  required String baseUrl,
  required String apiKey,
  required bool forVision,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.9,
      child: ModelPickerSheet(
        baseUrl: baseUrl,
        apiKey: apiKey,
        forVision: forVision,
      ),
    ),
  );
}

class ModelPickerSheet extends ConsumerStatefulWidget {
  const ModelPickerSheet({
    super.key,
    required this.baseUrl,
    required this.apiKey,
    required this.forVision,
  });

  final String baseUrl;
  final String apiKey;
  final bool forVision;

  @override
  ConsumerState<ModelPickerSheet> createState() => _ModelPickerSheetState();
}

class _ModelPickerSheetState extends ConsumerState<ModelPickerSheet> {
  final TextEditingController _search = TextEditingController();
  List<AiModelInfo>? _models;
  String? _error;
  bool _loading = false;
  bool _imagesOnly = false;
  bool _freeOnly = false;

  @override
  void initState() {
    super.initState();
    _imagesOnly = widget.forVision;
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final models = await ref
          .read(providerDiscoveryProvider)
          .fetchModels(baseUrl: widget.baseUrl, apiKey: widget.apiKey);
      if (!mounted) return;
      setState(() {
        _models = models;
        _loading = false;
      });
    } on ModelDiscoveryException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Не удалось получить модели: $error';
        _loading = false;
      });
    }
  }

  List<AiModelInfo> get _visibleModels {
    final models = _models ?? const <AiModelInfo>[];
    final query = _search.text.trim().toLowerCase();
    return models
        .where((model) {
          if (_imagesOnly && !model.supportsImages) return false;
          if (_freeOnly && !model.isFree) return false;
          if (query.isEmpty) return true;
          return model.id.toLowerCase().contains(query) ||
              (model.name?.toLowerCase().contains(query) ?? false);
        })
        .toList(growable: false);
  }

  Future<void> _select(AiModelInfo model) async {
    if (widget.forVision && !model.supportsImages) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Модель без заявленной поддержки фото'),
          content: Text(
            '${model.id} не указывает image во входных модальностях. '
            'Если отправить фото, провайдер может ответить ошибкой. '
            'Всё равно выбрать?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Выбрать'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    if (!mounted) return;
    Navigator.of(context).pop(model.id);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final models = _visibleModels;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.forVision
                          ? 'Модели для фото'
                          : 'Модели для текста',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      widget.baseUrl,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Обновить',
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh),
              ),
              IconButton(
                tooltip: 'Закрыть',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Поиск по ID или названию',
              prefixIcon: Icon(Icons.search, size: 20),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Wrap(
            spacing: 8,
            children: [
              FilterChip(
                label: const Text('Понимают фото'),
                selected: _imagesOnly,
                onSelected: (value) => setState(() => _imagesOnly = value),
              ),
              FilterChip(
                label: const Text('Бесплатные'),
                selected: _freeOnly,
                onSelected: (value) => setState(() => _freeOnly = value),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Expanded(child: _buildBody(theme, models)),
      ],
    );
  }

  Widget _buildBody(ThemeData theme, List<AiModelInfo> models) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off, size: 36, color: theme.colorScheme.error),
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('Повторить')),
            ],
          ),
        ),
      );
    }
    if (models.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Ничего не найдено. Снимите фильтры или измените запрос.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Найдено: ${models.length}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
            itemCount: models.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final model = models[index];
              return ListTile(
                onTap: () => _select(model),
                leading: Icon(
                  model.supportsImages
                      ? Icons.image_outlined
                      : Icons.chat_bubble_outline,
                  color: model.supportsImages
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
                title: Text(
                  model.id,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  [
                    if (model.name != null && model.name != model.id)
                      model.name!,
                    if (model.contextLabel.isNotEmpty)
                      'контекст ${model.contextLabel}',
                    model.priceLabel,
                  ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                trailing: model.isFree
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'free',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onPrimaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      )
                    : null,
              );
            },
          ),
        ),
      ],
    );
  }
}
