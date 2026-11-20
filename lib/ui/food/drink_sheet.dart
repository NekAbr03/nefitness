import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/day_key.dart';
import '../../data/models/enums.dart';
import '../../providers/food_providers.dart';
import '../common/format.dart';

Future<void> showDrinkSheet(
  BuildContext context, {
  String? day,
  DrinkKind initialKind = DrinkKind.water,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: DrinkSheet(day: day, initialKind: initialKind),
    ),
  );
}

class DrinkSheet extends ConsumerStatefulWidget {
  const DrinkSheet({super.key, this.day, this.initialKind = DrinkKind.water});

  final String? day;
  final DrinkKind initialKind;

  @override
  ConsumerState<DrinkSheet> createState() => _DrinkSheetState();
}

class _DrinkSheetState extends ConsumerState<DrinkSheet> {
  late DrinkKind _kind = widget.initialKind;
  late final TextEditingController _volume = TextEditingController(text: '250');
  late final TextEditingController _kcal = TextEditingController(
    text: _defaultKcal(_kind, 250),
  );
  late final TextEditingController _name = TextEditingController();
  bool _kcalTouched = false;
  bool _saving = false;
  String? _error;

  static String _defaultKcal(DrinkKind kind, double volumeMl) {
    if (kind == DrinkKind.water) return '0';
    final value = kind.defaultKcalPer100Ml * volumeMl / 100;
    if (value <= 0) return '0';
    return value.roundToDouble() == value
        ? value.round().toString()
        : value.toStringAsFixed(1);
  }

  @override
  void dispose() {
    _volume.dispose();
    _kcal.dispose();
    _name.dispose();
    super.dispose();
  }

  double get _volumeMl {
    final value = double.tryParse(_volume.text.replaceAll(',', '.').trim());
    return value == null || value <= 0 ? 0 : value;
  }

  double get _kcalValue {
    final value = double.tryParse(_kcal.text.replaceAll(',', '.').trim());
    return value == null || value < 0 ? 0 : value;
  }

  DateTime get _consumedAt {
    final day = widget.day;
    if (day == null || day == todayKey()) return DateTime.now();
    return dayStart(day).add(const Duration(hours: 12));
  }

  void _selectKind(DrinkKind kind) {
    setState(() {
      _kind = kind;
      _kcalTouched = false;
      _kcal.text = _defaultKcal(kind, _volumeMl == 0 ? 250 : _volumeMl);
    });
  }

  void _setVolume(double ml) {
    setState(() {
      _volume.text = ml.round().toString();
      if (!_kcalTouched) {
        _kcal.text = _defaultKcal(_kind, ml);
      }
    });
  }

  Future<void> _save() async {
    if (_volumeMl <= 0) {
      setState(() => _error = 'Укажите объём напитка');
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
          .addDrink(
            kind: _kind,
            volumeMl: _volumeMl,
            kcal: _kcalValue,
            name: _name.text,
            consumedAt: _consumedAt,
          );
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(content: Text('${_kind.label} добавлен в напитки')),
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
    final showKcal = _kind != DrinkKind.water;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                _kind == DrinkKind.water
                    ? Icons.water_drop_outlined
                    : Icons.local_cafe_outlined,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Text(
                'Добавить напиток',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final kind in DrinkKind.values)
                ChoiceChip(
                  label: Text(kind.label),
                  selected: _kind == kind,
                  onSelected: (_) => _selectKind(kind),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _volume,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) {
              if (!_kcalTouched) {
                _kcal.text = _defaultKcal(_kind, _volumeMl);
              }
              setState(() {});
            },
            decoration: const InputDecoration(
              labelText: 'Объём',
              suffixText: 'мл',
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final ml in const [200.0, 250.0, 300.0, 500.0])
                ActionChip(
                  label: Text(formatMl(ml)),
                  onPressed: () => _setVolume(ml),
                ),
            ],
          ),
          if (showKcal) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _kcal,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() => _kcalTouched = true),
              decoration: InputDecoration(
                labelText: 'Калории',
                suffixText: 'ккал',
                helperText: _kind == DrinkKind.alcohol
                    ? 'Укажите калории по бутылке или порции'
                    : 'Можно оставить 0 для чая и кофе без добавок',
              ),
            ),
          ],
          if (_kind != DrinkKind.water) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Название',
                hintText: 'Например, капучино',
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.add, size: 20),
            label: Text(_saving ? 'Добавляем…' : 'Добавить в дневник'),
          ),
        ],
      ),
    );
  }
}
