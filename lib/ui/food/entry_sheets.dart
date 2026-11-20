import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/day_key.dart';
import '../../data/models/enums.dart';
import '../../data/models/food_entry.dart';
import '../../data/models/food_product.dart';
import '../../data/models/measurement.dart';
import '../../data/models/nutrition_facts.dart';
import '../../data/services/ai_food_parser.dart';
import '../../providers/app_providers.dart';
import '../../providers/dashboard_providers.dart';
import '../../providers/food_providers.dart';
import '../../providers/settings_providers.dart';
import '../common/format.dart';

Future<void> showQuickAddSheet(
  BuildContext context,
  FoodProduct product, {
  MealType initialMeal = MealType.breakfast,
  String? day,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: QuickAddSheet(
        product: product,
        initialMeal: initialMeal,
        day: day,
      ),
    ),
  );
}

class QuickAddSheet extends ConsumerStatefulWidget {
  const QuickAddSheet({
    super.key,
    required this.product,
    required this.initialMeal,
    this.day,
  });

  final FoodProduct product;
  final MealType initialMeal;
  final String? day;

  @override
  ConsumerState<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends ConsumerState<QuickAddSheet> {
  late final TextEditingController _gramsController = TextEditingController(
    text: formatGrams(widget.product.defaultGrams),
  );
  late MealType _meal = widget.initialMeal;
  late bool _isFavorite = widget.product.isFavorite;
  bool _saving = false;
  String? _error;

  Future<void> _toggleFavorite() async {
    final next = !_isFavorite;
    setState(() => _isFavorite = next);
    await ref
        .read(foodActionsProvider)
        .setFavorite(widget.product, isFavorite: next);
  }

  @override
  void dispose() {
    _gramsController.dispose();
    super.dispose();
  }

  double get _grams {
    final value = double.tryParse(
      _gramsController.text.replaceAll(',', '.').trim(),
    );
    return value == null || value <= 0 ? 0 : value;
  }

  bool get _isDrink => widget.product.drinkKind != null;

  DateTime get _consumedAt {
    final day = widget.day;
    if (day == null || day == todayKey()) return DateTime.now();
    return dayStart(day).add(const Duration(hours: 12));
  }

  Future<void> _add() async {
    if (_grams <= 0) {
      setState(
        () => _error = _isDrink ? 'Укажите объём' : 'Укажите вес порции',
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
          .quickAddProduct(
            widget.product,
            mealType: _meal,
            grams: _grams,
            consumedAt: _consumedAt,
          );
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${widget.product.name} добавлен в ${_meal.label.toLowerCase()}',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Не удалось добавить: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final facts = widget.product.factsFor(_grams);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.product.name,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                tooltip: _isFavorite ? 'Убрать из избранного' : 'В избранное',
                onPressed: _toggleFavorite,
                icon: Icon(
                  _isFavorite ? Icons.star : Icons.star_border,
                  color: _isFavorite ? theme.colorScheme.primary : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${formatKcal(widget.product.per100.kcal)} ккал на 100 ${_isDrink ? 'мл' : 'г'}'
            '${widget.product.brand == null ? '' : ' · ${widget.product.brand}'}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _gramsController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: _isDrink ? 'Объём' : 'Порция',
                    suffixText: _isDrink ? 'мл' : 'г',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: Text(
                  '${formatKcal(facts.kcal)} ккал\n'
                  'Б ${formatGrams(facts.proteinG)} · Ж ${formatGrams(facts.fatG)} · У ${formatGrams(facts.carbsG)}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_isDrink)
            Text(
              'Попадёт в «Напитки»',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            _MealChips(
              selected: _meal,
              onChanged: (meal) => setState(() => _meal = meal),
            ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving ? null : _add,
            child: Text(_saving ? 'Добавляем…' : 'Добавить'),
          ),
        ],
      ),
    );
  }
}

Future<void> showEditEntrySheet(BuildContext context, FoodEntry entry) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: EditEntrySheet(entry: entry),
    ),
  );
}

class EditEntrySheet extends ConsumerStatefulWidget {
  const EditEntrySheet({super.key, required this.entry});

  final FoodEntry entry;

  @override
  ConsumerState<EditEntrySheet> createState() => _EditEntrySheetState();
}

class _EditEntrySheetState extends ConsumerState<EditEntrySheet> {
  late final TextEditingController _nameController = TextEditingController(
    text: widget.entry.name,
  );
  late final TextEditingController _gramsController = TextEditingController(
    text: formatGrams(widget.entry.grams),
  );
  late MealType _meal = widget.entry.mealType;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _gramsController.dispose();
    super.dispose();
  }

  double get _grams {
    final value = double.tryParse(
      _gramsController.text.replaceAll(',', '.').trim(),
    );
    return value == null || value <= 0 ? 0 : value;
  }

  NutritionFacts get _facts {
    final referenceGrams = widget.entry.grams;
    final referenceKcal = widget.entry.facts.kcal;
    if (referenceGrams <= 0 || referenceKcal <= 0 || _grams <= 0) {
      return NutritionFacts.zero;
    }
    return widget.entry.facts.scaled(_grams / referenceGrams);
  }

  Future<void> _save() async {
    if (_grams <= 0) {
      setState(
        () => _error = widget.entry.isDrink
            ? 'Укажите объём напитка'
            : 'Укажите вес порции',
      );
      return;
    }
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Название не может быть пустым');
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final updated = widget.entry.copyWith(
        name: name,
        mealType: _meal,
        grams: _grams,
        facts: _facts,
      );
      await ref.read(foodActionsProvider).updateEntry(updated);
      navigator.pop();
      messenger.showSnackBar(const SnackBar(content: Text('Запись обновлена')));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Не удалось сохранить: $error';
      });
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Удалить запись?'),
        content: Text(
          '«${widget.entry.name}» исчезнет из дневника за сегодня.',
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
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final id = widget.entry.id;
    if (id == null) return;
    try {
      await ref.read(foodActionsProvider).deleteEntry(id);
      navigator.pop();
      messenger.showSnackBar(const SnackBar(content: Text('Запись удалена')));
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Не удалось удалить: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final facts = _facts;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.entry.isDrink ? 'Изменить напиток' : 'Изменить запись',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _nameController,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Название'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _gramsController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: widget.entry.isDrink ? 'Объём' : 'Порция',
              suffixText: widget.entry.isDrink ? 'мл' : 'г',
            ),
          ),
          const SizedBox(height: 10),
          Text(
            widget.entry.isDrink
                ? '${formatKcal(facts.kcal)} ккал'
                : '${formatKcal(facts.kcal)} ккал · Б ${formatGrams(facts.proteinG)} · '
                      'Ж ${formatGrams(facts.fatG)} · У ${formatGrams(facts.carbsG)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (!widget.entry.isDrink) ...[
            const SizedBox(height: 14),
            _MealChips(
              selected: _meal,
              onChanged: (meal) => setState(() => _meal = meal),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              IconButton.outlined(
                tooltip: 'Удалить',
                onPressed: _busy ? null : _delete,
                icon: const Icon(Icons.delete_outline),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: _busy ? null : _save,
                  child: Text(_busy ? 'Сохраняем…' : 'Сохранить'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> showWeightSheet(BuildContext context, {String? day}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: WeightSheet(day: day),
    ),
  );
}

class WeightSheet extends ConsumerStatefulWidget {
  const WeightSheet({super.key, this.day});

  final String? day;

  @override
  ConsumerState<WeightSheet> createState() => _WeightSheetState();
}

class _WeightSheetState extends ConsumerState<WeightSheet> {
  final TextEditingController _weightController = TextEditingController();
  final TextEditingController _fatController = TextEditingController();
  final TextEditingController _muscleController = TextEditingController();
  final TextEditingController _bmrController = TextEditingController();
  final TextEditingController _visceralController = TextEditingController();
  bool _saving = false;
  bool _recognizing = false;
  MeasurementSource _source = MeasurementSource.manual;
  String? _error;
  String? _importHint;

  @override
  void initState() {
    super.initState();
    final latest = ref.read(dashboardProvider).asData?.value.latestMeasurement;
    if (latest != null) {
      _weightController.text = formatWeight(latest.weightKg);
      if (latest.bodyFatPct != null) {
        _fatController.text = latest.bodyFatPct!.toStringAsFixed(1);
      }
      if (latest.muscleMassKg != null) {
        _muscleController.text = latest.muscleMassKg!.toStringAsFixed(1);
      }
      if (latest.bmrKcal != null) {
        _bmrController.text = latest.bmrKcal!.round().toString();
      }
    }
  }

  @override
  void dispose() {
    _weightController.dispose();
    _fatController.dispose();
    _muscleController.dispose();
    _bmrController.dispose();
    _visceralController.dispose();
    super.dispose();
  }

  Future<void> _importScreenshot() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery);
    if (file == null || !mounted) return;

    final settings = ref.read(settingsControllerProvider).asData?.value;
    final apiKey = ref.read(apiKeyControllerProvider).asData?.value;
    if (settings == null || apiKey == null || apiKey.isEmpty) {
      setState(() {
        _error = 'Сначала укажите провайдера и API-ключ в настройках.';
      });
      return;
    }

    setState(() {
      _recognizing = true;
      _error = null;
      _importHint = null;
    });

    try {
      final bytes =
          await FlutterImageCompress.compressWithFile(
            file.path,
            minWidth: 1440,
            minHeight: 1440,
            quality: 82,
            format: CompressFormat.jpeg,
          ) ??
          await file.readAsBytes();

      final reading = await ref
          .read(aiFoodParserProvider)
          .parseScaleScreenshot(
            settings: settings,
            apiKey: apiKey,
            imageBytes: bytes,
          );

      if (!mounted) return;
      setState(() {
        _weightController.text = formatWeight(reading.weightKg);
        _fatController.text = reading.bodyFatPct == null
            ? ''
            : reading.bodyFatPct!.toStringAsFixed(1);
        _muscleController.text = reading.muscleMassKg == null
            ? ''
            : reading.muscleMassKg!.toStringAsFixed(1);
        _bmrController.text = reading.bmrKcal == null
            ? ''
            : reading.bmrKcal!.round().toString();
        _visceralController.text = reading.visceralFat == null
            ? ''
            : reading.visceralFat!.toStringAsFixed(1);
        _source = MeasurementSource.screenshot;
        _recognizing = false;
        _importHint =
            'Данные со скриншота подставлены — проверьте перед '
            'сохранением.';
      });
    } on AiParserException catch (error) {
      if (!mounted) return;
      setState(() {
        _recognizing = false;
        _error = error.visionLikelyUnsupported
            ? '${error.message}\nМодель не принимает изображения — выберите '
                  'мультимодальную модель для фото в настройках.'
            : error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _recognizing = false;
        _error = 'Не удалось разобрать скриншот: $error';
      });
    }
  }

  Future<void> _save() async {
    final weight = double.tryParse(
      _weightController.text.replaceAll(',', '.').trim(),
    );
    if (weight == null || weight < 25 || weight > 350) {
      setState(() => _error = 'Введите вес от 25 до 350 кг');
      return;
    }

    final fatRaw = double.tryParse(
      _fatController.text.replaceAll(',', '.').trim(),
    );
    if (fatRaw != null && (fatRaw < 1 || fatRaw > 70)) {
      setState(() => _error = 'Процент жира должен быть от 1 до 70');
      return;
    }

    final muscleRaw = double.tryParse(
      _muscleController.text.replaceAll(',', '.').trim(),
    );
    if (muscleRaw != null && (muscleRaw < 5 || muscleRaw > 150)) {
      setState(() => _error = 'Мышечная масса должна быть от 5 до 150 кг');
      return;
    }
    final bmrRaw = double.tryParse(_bmrController.text.trim());
    if (bmrRaw != null && (bmrRaw < 600 || bmrRaw > 5000)) {
      setState(() => _error = 'BMR должен быть от 600 до 5000 ккал');
      return;
    }
    final visceralRaw = _visceralController.text.trim();
    final note = visceralRaw.isEmpty ? null : 'Висцеральный жир: $visceralRaw';

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final day = widget.day;
      final measuredAt = day == null || day == todayKey()
          ? DateTime.now()
          : dayStart(day).add(const Duration(hours: 12));
      await ref
          .read(appDatabaseProvider)
          .measurements
          .insert(
            Measurement.at(
              measuredAt: measuredAt,
              weightKg: weight,
              bodyFatPct: fatRaw,
              muscleMassKg: muscleRaw,
              bmrKcal: bmrRaw,
              source: _source,
              note: note,
            ),
          );
      ref.invalidate(dashboardProvider);
      ref.invalidate(measurementsProvider);
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(content: Text('Вес ${formatWeight(weight)} кг сохранён')),
      );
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

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Замер веса',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'BMR и расход посчитаются по последнему замеру. '
            'Процент жира включает формулу Katch-McArdle.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _saving || _recognizing ? null : _importScreenshot,
            icon: _recognizing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.image_outlined, size: 18),
            label: Text(
              _recognizing
                  ? 'Читаем скриншот…'
                  : 'Заполнить из скриншота Xiaomi Home',
            ),
          ),
          if (_importHint != null) ...[
            const SizedBox(height: 8),
            Text(
              _importHint!,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _weightController,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Вес',
              suffixText: 'кг',
            ),
          ),
          const SizedBox(height: 12),
          const SizedBox(height: 12),
          TextField(
            controller: _fatController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Процент жира (необязательно)',
              suffixText: '%',
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _muscleController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Мышцы',
                    suffixText: 'кг',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _bmrController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'BMR',
                    suffixText: 'ккал',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _visceralController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Висцеральный жир (необязательно)',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Сохраняем…' : 'Сохранить замер'),
          ),
        ],
      ),
    );
  }
}

class _MealChips extends StatelessWidget {
  const _MealChips({required this.selected, required this.onChanged});

  final MealType selected;
  final ValueChanged<MealType> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final meal in MealType.values)
          if (meal != MealType.drinks)
            ChoiceChip(
              label: Text(meal.label),
              selected: selected == meal,
              onSelected: (_) => onChanged(meal),
            ),
      ],
    );
  }
}
