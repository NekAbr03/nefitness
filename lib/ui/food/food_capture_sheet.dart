import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/ai_presets.dart';
import '../../core/day_key.dart';
import '../../data/models/enums.dart';
import '../../data/models/nutrition_facts.dart';
import '../../data/models/parsed_meal.dart';
import '../../data/services/ai_food_parser.dart';
import '../../data/services/open_food_facts_service.dart';
import '../../providers/food_providers.dart';
import '../../providers/settings_providers.dart';
import '../common/format.dart';
import 'barcode_scanner_page.dart';

Future<void> showFoodCaptureSheet(
  BuildContext context, {
  MealType initialMeal = MealType.lunch,
  String? day,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.9,
        child: FoodCaptureSheet(initialMeal: initialMeal, day: day),
      ),
    ),
  );
}

class FoodCaptureSheet extends ConsumerStatefulWidget {
  const FoodCaptureSheet({super.key, required this.initialMeal, this.day});

  final MealType initialMeal;
  final String? day;

  @override
  ConsumerState<FoodCaptureSheet> createState() => _FoodCaptureSheetState();
}

enum _Stage { input, review }

class _DraftItem {
  _DraftItem(this.original)
    : gramsController = TextEditingController(
        text: formatGrams(original.grams),
      );

  final ParsedFoodItem original;
  final TextEditingController gramsController;

  ParsedFoodItem get current {
    final parsed = double.tryParse(
      gramsController.text.replaceAll(',', '.').trim(),
    );
    return original.withGrams(parsed ?? original.grams);
  }

  void dispose() => gramsController.dispose();
}

class _FoodCaptureSheetState extends ConsumerState<FoodCaptureSheet> {
  late MealType _meal = widget.initialMeal;
  final TextEditingController _textController = TextEditingController();

  _Stage _stage = _Stage.input;
  Uint8List? _imageBytes;
  bool _busy = false;
  bool _saving = false;
  bool _visionUnsupported = false;
  String? _error;
  String? _advice;
  FoodSource _source = FoodSource.ai;
  List<_DraftItem> _drafts = const [];

  @override
  void dispose() {
    _textController.dispose();
    for (final draft in _drafts) {
      draft.dispose();
    }
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    if (source == ImageSource.camera) {
      final status = await Permission.camera.request();
      if (!status.isGranted) {
        _showMessage('Без доступа к камере фото не сделать');
        return;
      }
    }

    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: source,
      maxWidth: 2200,
      imageQuality: 92,
    );
    if (file == null) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final bytes = await FlutterImageCompress.compressWithFile(
        file.path,
        minWidth: 1280,
        minHeight: 1280,
        quality: 70,
        format: CompressFormat.jpeg,
      );
      final result = bytes ?? await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _imageBytes = result;
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Не удалось подготовить фото';
      });
    }
  }

  Future<void> _scanBarcode() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const BarcodeScannerPage()),
    );
    if (code == null || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final product = await ref
          .read(openFoodFactsProvider)
          .fetchByBarcode(code);
      if (!mounted) return;
      if (product == null) {
        setState(() {
          _busy = false;
          _error =
              'Штрихкод $code не найден в OpenFoodFacts. '
              'Опишите продукт текстом — распознает модель.';
        });
        return;
      }
      _showReview(
        ParsedMeal(
          items: [ParsedFoodItem.fromProduct(product)],
          advice:
              'Данные из OpenFoodFacts. Проверьте граммовку перед сохранением.',
          source: FoodSource.barcode,
        ),
      );
    } on OpenFoodFactsException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    } finally {
      if (mounted && _stage == _Stage.input) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _recognize() async {
    final settings = ref.read(settingsControllerProvider).asData?.value;
    final apiKey = ref.read(apiKeyControllerProvider).asData?.value;

    if (settings == null || !settings.isProviderConfigured) {
      setState(() {
        _error = 'Сначала заполните Base URL и Model ID в настройках.';
      });
      return;
    }
    if (apiKey == null || apiKey.isEmpty) {
      setState(() {
        _error =
            'Добавьте API-ключ в настройках — он хранится только на телефоне.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final result = await ref
          .read(aiFoodParserProvider)
          .parse(
            settings: settings,
            apiKey: apiKey,
            mealType: _meal,
            text: _textController.text,
            imageBytes: _imageBytes,
          );
      if (!mounted) return;
      _showReview(result);
    } on AiParserException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _visionUnsupported = error.visionLikelyUnsupported;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Не удалось распознать: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Провайдер отверг картинку: подставляем мультимодальную модель пресета
  /// и повторяем запрос без похода в настройки.
  Future<void> _useVisionModel() async {
    final settings = ref.read(settingsControllerProvider).asData?.value;
    if (settings == null) return;
    final preset = AiPreset.forPreset(settings.providerPreset);
    if (preset.visionSuggestions.isEmpty) {
      setState(() {
        _error = 'Укажите мультимодальную модель для фото в настройках.';
        _visionUnsupported = false;
      });
      return;
    }

    final model = preset.visionSuggestions.first;
    await ref
        .read(settingsControllerProvider.notifier)
        .updateWith((current) => current.copyWith(visionModelId: model));

    if (!mounted) return;
    setState(() {
      _visionUnsupported = false;
      _error = null;
    });
    _showMessage('Подставлена модель $model');
    await _recognize();
  }

  void _showReview(ParsedMeal meal) {
    for (final draft in _drafts) {
      draft.dispose();
    }
    setState(() {
      _drafts = meal.items.map(_DraftItem.new).toList(growable: false);
      _advice = meal.advice;
      _source = meal.source;
      _stage = _Stage.review;
      _busy = false;
      _error = null;
    });
  }

  void _backToInput() {
    for (final draft in _drafts) {
      draft.dispose();
    }
    setState(() {
      _drafts = const [];
      _advice = null;
      _stage = _Stage.input;
      _error = null;
    });
  }

  /// Для прошлых дней ставим полдень выбранной даты, для сегодня — текущее время.
  DateTime get _consumedAt {
    final day = widget.day;
    if (day == null || day == todayKey()) return DateTime.now();
    return dayStart(day).add(const Duration(hours: 12));
  }

  Future<void> _save() async {
    final items = _drafts
        .map((draft) => draft.current)
        .where(
          (item) => item.grams > 0 && (item.facts.kcal > 0 || item.isDrink),
        )
        .toList(growable: false);

    if (items.isEmpty) {
      setState(() => _error = 'Нет позиций с ненулевой калорийностью.');
      return;
    }
    if (_meal == MealType.drinks && items.any((item) => !item.isDrink)) {
      setState(
        () => _error =
            'В «Напитки» можно добавлять только напитки. Выберите другой приём '
            'пищи для еды.',
      );
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await ref
          .read(foodActionsProvider)
          .saveParsedMeal(
            ParsedMeal(items: items, advice: _advice, source: _source),
            mealType: _meal,
            consumedAt: _consumedAt,
          );
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            items.length == 1
                ? 'Добавлено: ${items.first.name}'
                : 'Добавлено позиций: ${items.length}',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Не удалось сохранить: $error';
      });
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _stage == _Stage.input
                      ? (_meal == MealType.drinks
                            ? 'Добавить напиток'
                            : 'Добавить еду')
                      : 'Проверьте порции',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Закрыть',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              _MealSelector(
                selected: _meal,
                onChanged: (meal) => setState(() => _meal = meal),
              ),
              const SizedBox(height: 16),
              if (_stage == _Stage.input)
                ..._buildInput(theme)
              else
                ..._buildReview(theme),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _buildInput(ThemeData theme) {
    final isDrink = _meal == MealType.drinks;
    return [
      TextField(
        controller: _textController,
        minLines: 3,
        maxLines: 6,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          hintText: isDrink
              ? 'Например: кола 0,5 л, капучино 300 мл, вода 250 мл'
              : 'Например: 200 г творога 5%, кофе с молоком и банан',
          labelText: isDrink ? 'Что вы выпили' : 'Что вы съели',
          alignLabelWithHint: true,
        ),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _busy ? null : () => _pickImage(ImageSource.camera),
              icon: const Icon(Icons.photo_camera_outlined, size: 20),
              label: const Text('Фото'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _busy ? null : () => _pickImage(ImageSource.gallery),
              icon: const Icon(Icons.photo_library_outlined, size: 20),
              label: const Text('Галерея'),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: _busy ? null : _scanBarcode,
        icon: const Icon(Icons.qr_code_scanner, size: 20),
        label: const Text('Сканировать штрихкод (без расхода токенов)'),
      ),
      if (_imageBytes != null) ...[
        const SizedBox(height: 14),
        Stack(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.memory(
                _imageBytes!,
                height: 160,
                width: double.infinity,
                fit: BoxFit.cover,
                cacheWidth: 900,
                cacheHeight: 320,
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: Material(
                color: Colors.black54,
                shape: const CircleBorder(),
                child: IconButton(
                  tooltip: 'Убрать фото',
                  onPressed: () => setState(() => _imageBytes = null),
                  icon: const Icon(Icons.close, color: Colors.white, size: 18),
                ),
              ),
            ),
          ],
        ),
      ],
      if (_error != null) ...[
        const SizedBox(height: 12),
        _ErrorBanner(message: _error!),
        if (_visionUnsupported) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy ? null : _useVisionModel,
            icon: const Icon(Icons.visibility_outlined, size: 18),
            label: const Text('Подставить vision-модель и повторить'),
          ),
        ],
      ],
      const SizedBox(height: 18),
      FilledButton.icon(
        onPressed: _busy ? null : _recognize,
        icon: _busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.auto_awesome, size: 20),
        label: Text(_busy ? 'Распознаём…' : 'Распознать'),
      ),
      const SizedBox(height: 10),
      Text(
        'Модель посчитает КБЖУ и предложит, как добрать баланс дня. '
        'Фото сжимается до отправки.',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    ];
  }

  List<Widget> _buildReview(ThemeData theme) {
    final totals = _drafts.fold(
      NutritionFacts.zero,
      (sum, draft) => sum + draft.current.facts,
    );

    return [
      if (_drafts.isNotEmpty)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            'Итого: ${formatKcal(totals.kcal)} ккал · '
            'Б ${formatGrams(totals.proteinG)} · '
            'Ж ${formatGrams(totals.fatG)} · '
            'У ${formatGrams(totals.carbsG)}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onPrimaryContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      const SizedBox(height: 12),
      for (final draft in _drafts)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _DraftCard(draft: draft, onChanged: () => setState(() {})),
        ),
      if (_advice != null && _advice!.isNotEmpty) ...[
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.lightbulb_outline,
                size: 20,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(_advice!, style: theme.textTheme.bodySmall)),
            ],
          ),
        ),
      ],
      if (_error != null) ...[
        const SizedBox(height: 12),
        _ErrorBanner(message: _error!),
      ],
      const SizedBox(height: 18),
      Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: _saving ? null : _backToInput,
              child: const Text('Назад'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check, size: 20),
              label: Text(
                _saving ? 'Сохраняем…' : 'Сохранить ${_drafts.length} поз.',
              ),
            ),
          ),
        ],
      ),
    ];
  }
}

class _MealSelector extends StatelessWidget {
  const _MealSelector({required this.selected, required this.onChanged});

  final MealType selected;
  final ValueChanged<MealType> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final meal in MealType.values)
          ChoiceChip(
            label: Text(meal.label),
            selected: selected == meal,
            onSelected: (_) => onChanged(meal),
          ),
      ],
    );
  }
}

class _DraftCard extends StatelessWidget {
  const _DraftCard({required this.draft, required this.onChanged});

  final _DraftItem draft;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = draft.current;
    final isDrink = item.drinkKind != null;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (isDrink) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Напиток · ${item.drinkKind!.label}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                SizedBox(
                  width: 96,
                  child: TextField(
                    controller: draft.gramsController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textAlign: TextAlign.end,
                    onChanged: (_) => onChanged(),
                    decoration: InputDecoration(
                      suffixText: isDrink ? 'мл' : 'г',
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${formatKcal(item.facts.kcal)} ккал · Б ${formatGrams(item.facts.proteinG)} · '
              'Ж ${formatGrams(item.facts.fatG)} · У ${formatGrams(item.facts.carbsG)}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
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
              style: TextStyle(color: scheme.onErrorContainer, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
