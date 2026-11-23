import 'dart:async';

import 'dart:convert';

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/ai_presets.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/enums.dart';
import '../../data/models/user_profile.dart';
import '../../data/services/ai_food_parser.dart';
import '../../data/services/backup_service.dart';
import '../../providers/app_providers.dart';
import '../../providers/chat_providers.dart';
import '../../providers/dashboard_providers.dart';
import '../../providers/discovery_providers.dart';
import '../../providers/food_providers.dart';
import '../../providers/memory_providers.dart';
import '../../providers/workout_providers.dart';
import '../../providers/widget_providers.dart';
import '../../providers/schedule_providers.dart';
import '../../providers/settings_providers.dart';
import '../common/format.dart';
import '../coach/coach_memory_screen.dart';
import '../schedule/schedule_import_sheet.dart';
import 'backup_settings_screen.dart';
import 'calendar_settings_screen.dart';
import 'model_picker_sheet.dart';
import 'provider_picker_sheet.dart';

/// BYOK-настройки: провайдер, ключ, модели и личные цели.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider);
    final apiKey = ref.watch(apiKeyControllerProvider);
    final profile = ref.watch(profileControllerProvider);

    final settingsValue = settings.asData?.value;
    final profileValue = profile.asData?.value;
    final keyLoaded = apiKey.asData != null;

    return Scaffold(
      appBar: AppBar(title: const Text('Настройки')),
      body: SafeArea(
        bottom: false,
        child: settingsValue == null || profileValue == null || !keyLoaded
            ? settings.hasError
                  ? _SettingsError(message: '${settings.error}')
                  : const Center(child: CircularProgressIndicator())
            : _SettingsBody(
                key: ValueKey(settingsValue.updatedAt.millisecondsSinceEpoch),
                settings: settingsValue,
                profile: profileValue,
                apiKey: apiKey.asData?.value,
              ),
      ),
    );
  }
}

class _SettingsError extends StatelessWidget {
  const _SettingsError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text('Не удалось загрузить настройки: $message'),
      ),
    );
  }
}

class _SettingsBody extends ConsumerStatefulWidget {
  const _SettingsBody({
    super.key,
    required this.settings,
    required this.profile,
    required this.apiKey,
  });

  final AppSettings settings;
  final UserProfile profile;
  final String? apiKey;

  @override
  ConsumerState<_SettingsBody> createState() => _SettingsBodyState();
}

class _SettingsBodyState extends ConsumerState<_SettingsBody> {
  late final TextEditingController _baseUrl;
  late final TextEditingController _textModel;
  late final TextEditingController _visionModel;
  late final TextEditingController _apiKey;
  late final TextEditingController _deficit;
  late final TextEditingController _protein;
  late final TextEditingController _activity;
  late final TextEditingController _height;
  late final TextEditingController _birthYear;
  late final TextEditingController _workStart;
  late final TextEditingController _workEnd;
  late WorkPattern _workPattern;

  bool _showKey = false;
  bool _saving = false;
  bool _testing = false;
  bool _testingVision = false;
  bool _backupBusy = false;
  String? _error;
  Timer? _detectTimer;
  String? _lastDetectedKey;

  @override
  void initState() {
    super.initState();
    _baseUrl = TextEditingController(text: widget.settings.baseUrl);
    _textModel = TextEditingController(text: widget.settings.textModelId);
    _visionModel = TextEditingController(text: widget.settings.visionModelId);
    _apiKey = TextEditingController(text: widget.apiKey ?? '');
    _deficit = TextEditingController(
      text: widget.profile.targetDeficitKcal.toString(),
    );
    _protein = TextEditingController(
      text: widget.profile.proteinGPerKg.toStringAsFixed(1),
    );
    _activity = TextEditingController(
      text: widget.profile.activityFactor.toStringAsFixed(2),
    );
    _height = TextEditingController(
      text: widget.profile.heightCm == null
          ? ''
          : widget.profile.heightCm!.toStringAsFixed(0),
    );
    _birthYear = TextEditingController(
      text: widget.profile.birthYear?.toString() ?? '',
    );
    _workStart = TextEditingController(
      text: widget.settings.workStartHour.toString(),
    );
    _workEnd = TextEditingController(
      text: widget.settings.workEndHour.toString(),
    );
    _workPattern = widget.settings.workPattern;
  }

  @override
  void didUpdateWidget(covariant _SettingsBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings.updatedAt != widget.settings.updatedAt) {
      _syncFromSettings();
    }
  }

  void _syncFromSettings() {
    _baseUrl.text = widget.settings.baseUrl;
    _textModel.text = widget.settings.textModelId;
    _visionModel.text = widget.settings.visionModelId;
  }

  @override
  void dispose() {
    _detectTimer?.cancel();
    for (final controller in [
      _baseUrl,
      _textModel,
      _visionModel,
      _apiKey,
      _deficit,
      _protein,
      _activity,
      _height,
      _birthYear,
      _workStart,
      _workEnd,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  AppSettings _composeSettings() {
    return widget.settings.copyWith(
      baseUrl: _baseUrl.text.trim(),
      textModelId: _textModel.text.trim(),
      visionModelId: _visionModel.text.trim(),
      workStartHour: int.tryParse(_workStart.text.trim()),
      workEndHour: int.tryParse(_workEnd.text.trim()),
      workPattern: _workPattern,
    );
  }

  Future<void> _save() async {
    final baseUrl = _baseUrl.text.trim();
    if (baseUrl.isEmpty || !baseUrl.startsWith('http')) {
      setState(
        () => _error = 'Base URL должен начинаться с http:// или https://',
      );
      return;
    }
    if (_textModel.text.trim().isEmpty) {
      setState(() => _error = 'Укажите Model ID для текста');
      return;
    }

    final deficit = int.tryParse(_deficit.text.trim());
    if (deficit == null || deficit < 0 || deficit > 1500) {
      setState(() => _error = 'Целевой дефицит — от 0 до 1500 ккал');
      return;
    }
    final protein = double.tryParse(_protein.text.replaceAll(',', '.').trim());
    if (protein == null || protein < 0.8 || protein > 3.5) {
      setState(() => _error = 'Белок — от 0.8 до 3.5 г на кг');
      return;
    }
    final activity = double.tryParse(
      _activity.text.replaceAll(',', '.').trim(),
    );
    if (activity == null || activity < 1.0 || activity > 2.2) {
      setState(() => _error = 'Коэффициент активности — от 1.0 до 2.2');
      return;
    }

    final workStart = int.tryParse(_workStart.text.trim());
    final workEnd = int.tryParse(_workEnd.text.trim());
    if (workStart == null ||
        workEnd == null ||
        workStart < 0 ||
        workStart > 23 ||
        workEnd < 1 ||
        workEnd > 24 ||
        workStart >= workEnd) {
      setState(() => _error = 'Рабочее окно: часы 0–24, начало раньше конца');
      return;
    }

    final heightRaw = double.tryParse(_height.text.replaceAll(',', '.').trim());
    if (_height.text.trim().isNotEmpty &&
        (heightRaw == null || heightRaw < 100 || heightRaw > 250)) {
      setState(() => _error = 'Рост — от 100 до 250 см');
      return;
    }
    final year = int.tryParse(_birthYear.text.trim());
    if (_birthYear.text.trim().isNotEmpty &&
        (year == null || year < 1900 || year > DateTime.now().year - 10)) {
      setState(() => _error = 'Год рождения выглядит некорректно');
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await ref
          .read(settingsControllerProvider.notifier)
          .save(_composeSettings());
      await ref.read(apiKeyControllerProvider.notifier).save(_apiKey.text);
      await ref
          .read(profileControllerProvider.notifier)
          .updateWith(
            (profile) => profile.copyWith(
              targetDeficitKcal: deficit,
              proteinGPerKg: protein,
              activityFactor: activity,
              heightCm: _height.text.trim().isEmpty ? null : heightRaw,
              birthYear: _birthYear.text.trim().isEmpty ? null : year,
            ),
          );
      messenger.showSnackBar(
        const SnackBar(content: Text('Настройки сохранены')),
      );
    } catch (error) {
      setState(() => _error = 'Не удалось сохранить: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _testConnection() async {
    final settings = _composeSettings();
    final key = _apiKey.text.trim();
    if (key.isEmpty) {
      setState(() => _error = 'Сначала введите API-ключ');
      return;
    }

    setState(() {
      _testing = true;
      _error = null;
    });

    try {
      final reply = await ref
          .read(aiFoodParserProvider)
          .testConnection(settings: settings, apiKey: key);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Связь есть'),
          content: Text('Модель ${settings.textModelId} ответила: «$reply»'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Ок'),
            ),
          ],
        ),
      );
    } on AiParserException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Ошибка проверки: $error');
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  /// Ключ OpenRouter начинается с sk-or-, Groq — с gsk_. Как только такой
  /// ключ вставлен, провайдер, Base URL и дефолтные модели подставляются сами.
  void _onKeyChanged(String value) {
    _detectTimer?.cancel();
    final key = value.trim();
    if (key.length < 8) return;

    _detectTimer = Timer(const Duration(milliseconds: 700), () async {
      if (!mounted || _lastDetectedKey == key) return;

      final detected = ref
          .read(providerDiscoveryProvider)
          .detectPreset(apiKey: key, baseUrl: _baseUrl.text);
      if (detected == null || detected == AiProviderPreset.custom) return;

      _lastDetectedKey = key;
      if (detected == widget.settings.providerPreset) return;

      // Сохраняем ключ, чтобы пересборка формы после смены пресета не потеряла ввод.
      await ref.read(apiKeyControllerProvider.notifier).save(key);
      await ref.read(settingsControllerProvider.notifier).applyPreset(detected);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Определён провайдер ${detected.label} — подставлены Base URL и модели',
          ),
        ),
      );
    });
  }

  Future<void> _pickModel({required bool forVision}) async {
    final picked = await showModelPickerSheet(
      context,
      baseUrl: _baseUrl.text.trim(),
      apiKey: _apiKey.text.trim(),
      forVision: forVision,
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (forVision) {
        _visionModel.text = picked;
      } else {
        _textModel.text = picked;
      }
      _error = null;
    });
  }

  Future<void> _testVision() async {
    final settings = _composeSettings();
    final key = _apiKey.text.trim();
    if (key.isEmpty) {
      setState(() => _error = 'Сначала введите API-ключ');
      return;
    }
    if (settings.visionModelId.trim().isEmpty) {
      setState(() => _error = 'Укажите Model ID для фото');
      return;
    }

    setState(() {
      _testingVision = true;
      _error = null;
    });

    try {
      final reply = await ref
          .read(aiFoodParserProvider)
          .testVision(settings: settings, apiKey: key);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Фото принимается'),
          content: Text(
            'Модель ${settings.visionModelId} обработала тестовую картинку '
            'и ответила: «$reply».',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Ок'),
            ),
          ],
        ),
      );
    } on AiParserException catch (error) {
      if (!mounted) return;
      final preset = AiPreset.forPreset(widget.settings.providerPreset);
      final suggestion = preset.visionSuggestions.isEmpty
          ? null
          : preset.visionSuggestions.first;
      setState(() {
        _error = error.visionLikelyUnsupported
            ? 'Модель ${settings.visionModelId} не принимает изображения. '
                  '${suggestion == null ? 'Укажите мультимодальную модель.' : 'Попробуйте $suggestion.'}'
            : error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Ошибка проверки фото: $error');
    } finally {
      if (mounted) setState(() => _testingVision = false);
    }
  }

  Future<void> _exportBackup() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _backupBusy = true);
    try {
      final file = await BackupService(
        ref.read(appDatabaseProvider),
      ).exportToFile();
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          subject: 'neFitness backup',
          text: 'Полный бэкап neFitness (JSON)',
        ),
      );
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Не удалось экспортировать: $error')),
      );
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  /// Сохранение через системный SAF-пикер: без доступа ко всем файлам.
  Future<void> _saveBackupToDevice() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _backupBusy = true);
    try {
      final data = await BackupService(
        ref.read(appDatabaseProvider),
      ).exportJson();
      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .split('.')
          .first;
      final bytes = Uint8List.fromList(
        utf8.encode(const JsonEncoder.withIndent('  ').convert(data)),
      );
      final uri = await FilePicker.saveFile(
        dialogTitle: 'Сохранить бэкап neFitness',
        fileName: 'nefitness-backup-$stamp.json',
        bytes: bytes,
        mimeType: 'application/json',
      );
      if (uri == null) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Бэкап сохранён в выбранную папку')),
      );
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Не удалось сохранить: $error')),
      );
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _importBackup() async {
    if (_backupBusy) return;
    final messenger = ScaffoldMessenger.of(context);
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (!mounted || picked.isEmpty) return;

    final file = picked.single;
    setState(() => _backupBusy = true);
    try {
      final bytes = await file.readAsBytes();
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) {
        setState(() => _error = 'Это не JSON-бэкап neFitness');
        return;
      }

      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Импортировать бэкап?'),
          content: const Text(
            'Все текущие данные (дневник, замеры, тренировки, чат) будут '
            'заменены содержимым файла. API-ключ останется прежним.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Импортировать'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;

      await BackupService(ref.read(appDatabaseProvider)).importJson(decoded);

      ref.invalidate(settingsControllerProvider);
      ref.invalidate(profileControllerProvider);
      ref.invalidate(dashboardProvider);
      ref.invalidate(todayEntriesProvider);
      ref.invalidate(quickProductsProvider);
      ref.invalidate(workoutPlanProvider);
      ref.invalidate(workoutWeekProvider);
      ref.invalidate(workoutProgramsProvider);
      ref.invalidate(exerciseCatalogProvider);
      ref.invalidate(chatControllerProvider);
      ref.invalidate(scheduleForDayProvider);
      ref.invalidate(scheduleUpcomingProvider);
      ref.invalidate(selectedCoachNoteProvider);
      ref.invalidate(selectedOverrideProvider);
      ref.invalidate(databaseStatsProvider);

      messenger.showSnackBar(
        const SnackBar(content: Text('Бэкап импортирован')),
      );
    } catch (error) {
      setState(() => _error = 'Импорт не удался: $error');
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _clearMemory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Очистить память тренера?'),
        content: const Text(
          'Все сохранённые факты удалятся. История чата, питание, замеры и '
          'тренировки останутся на месте.',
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
    if (confirmed != true || !mounted) return;
    await ref.read(coachMemoryActionsProvider).clear();
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Память тренера очищена')));
  }

  Future<void> _addWidget() async {
    final messenger = ScaffoldMessenger.of(context);
    final service = ref.read(widgetServiceProvider);
    await service.update();
    final pinned = await service.requestPin();
    if (!pinned) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Лаунчер не поддерживает добавление виджета. Добавьте его вручную '
            'через меню рабочего стола.',
          ),
        ),
      );
    }
  }

  Future<void> _openKeyPage() async {
    final preset = AiPreset.forPreset(widget.settings.providerPreset);
    if (preset.keysUrl.isEmpty) return;
    final launched = await launchUrl(
      Uri.parse(preset.keysUrl),
      mode: LaunchMode.externalApplication,
    );
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось открыть страницу ключей')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preset = widget.settings.providerPreset;
    final memoryCount =
        ref.watch(coachMemoryProvider).asData?.value.length ?? 0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 112),
      children: [
        _Section(
          title: 'Провайдер AI',
          subtitle:
              'Вставьте ключ — провайдер определится по префиксу, а Base URL и '
              'модели подставятся сами. Можно выбрать провайдера вручную.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () async {
                  final picked = await showProviderPickerSheet(
                    context,
                    selected: preset,
                  );
                  if (picked == null || picked == preset || !mounted) return;
                  await ref
                      .read(settingsControllerProvider.notifier)
                      .applyPreset(picked);
                },
                child: InputDecorator(
                  decoration: const InputDecoration(labelText: 'Провайдер'),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(preset.label),
                            if (AiPreset.forPreset(preset).baseUrl.isNotEmpty)
                              Text(
                                AiPreset.forPreset(preset).baseUrl,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const Icon(Icons.expand_more),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _apiKey,
                onChanged: _onKeyChanged,
                obscureText: !_showKey,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: 'API Key',
                  helperText:
                      'Хранится в Android Keystore, в бэкап не попадает',
                  suffixIcon: IconButton(
                    tooltip: _showKey ? 'Скрыть' : 'Показать',
                    onPressed: () => setState(() => _showKey = !_showKey),
                    icon: Icon(
                      _showKey ? Icons.visibility_off : Icons.visibility,
                    ),
                  ),
                ),
              ),
              if (preset != AiProviderPreset.custom)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _openKeyPage,
                    icon: const Icon(Icons.key, size: 18),
                    label: Text('Получить ключ ${preset.label}'),
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                'Модели',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _textModel,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Текстовая модель',
                  hintText: 'openai/gpt-oss-20b',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _visionModel,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Модель для фото',
                  hintText: 'google/gemma-4-31b-it:free',
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickModel(forVision: false),
                      icon: const Icon(Icons.list_alt, size: 18),
                      label: const Text('Выбрать текст'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickModel(forVision: true),
                      icon: const Icon(Icons.image_outlined, size: 18),
                      label: const Text('Выбрать фото'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Theme(
                data: theme.copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(top: 4),
                  title: const Text('Дополнительно'),
                  subtitle: const Text(
                    'Base URL, подсказки моделей и проверки',
                    style: TextStyle(fontSize: 12),
                  ),
                  children: [
                    TextField(
                      controller: _baseUrl,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Base URL',
                        hintText: 'https://openrouter.ai/api/v1',
                        helperText:
                            'Нужен только для своего прокси или нестандартного '
                            'провайдера',
                      ),
                    ),
                    if (AiPreset.forPreset(
                      preset,
                    ).visionSuggestions.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Модели, которые понимают фото:',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final model in AiPreset.forPreset(
                            preset,
                          ).visionSuggestions)
                            ActionChip(
                              label: Text(
                                model,
                                style: const TextStyle(fontSize: 11),
                              ),
                              onPressed: () {
                                setState(() {
                                  _visionModel.text = model;
                                  _error = null;
                                });
                              },
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _testingVision ? null : _testVision,
                      icon: _testingVision
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.image_outlined, size: 18),
                      label: Text(
                        _testingVision
                            ? 'Проверяем фото…'
                            : 'Проверить модель для фото',
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _testing ? null : _testConnection,
                      icon: _testing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.wifi_tethering, size: 18),
                      label: Text(_testing ? 'Проверяем…' : 'Проверить связь'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Section(
          title: 'Цели',
          subtitle: 'Цель по калориям считается как расход минус этот дефицит.',
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _deficit,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Дефицит',
                        suffixText: 'ккал',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _protein,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Белок',
                        suffixText: 'г/кг',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _activity,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Активность',
                        helperText: '1.2 покой · 1.55 средняя',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _height,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Рост',
                        suffixText: 'см',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _birthYear,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Год рождения (для формулы BMR)',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Section(
          title: 'График смен',
          subtitle:
              'Источник смен: события календаря или ручной импорт скриншота. '
              'Если календарь подключён, ввод смен не обязателен.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.settings.calendarEnabled) ...[
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('Из календаря')),
                    ButtonSegment(value: false, label: Text('Вручную')),
                  ],
                  selected: {widget.settings.useCalendarShifts},
                  showSelectedIcon: false,
                  onSelectionChanged: (values) {
                    ref
                        .read(settingsControllerProvider.notifier)
                        .updateWith(
                          (settings) => settings.copyWith(
                            useCalendarShifts: values.first,
                          ),
                        );
                  },
                ),
                const SizedBox(height: 12),
              ],
              if (widget.settings.calendarEnabled &&
                  widget.settings.useCalendarShifts)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.event_available,
                        size: 20,
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Смены и дела берутся из календаря. Импорт графика '
                          'не нужен.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else ...[
                const _ScheduleSummary(),
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  onPressed: () => showScheduleImportSheet(context),
                  icon: const Icon(Icons.calendar_month_outlined, size: 20),
                  label: const Text('Импортировать график'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Section(
          title: 'Данные',
          subtitle:
              'JSON-файл — переносимый снимок локальной базы. API-ключ в него '
              'не попадает. Для восстановления удобнее облачный бэкап.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton.tonalIcon(
                onPressed: _backupBusy ? null : _exportBackup,
                icon: const Icon(Icons.ios_share, size: 18),
                label: const Text('Поделиться JSON'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _backupBusy ? null : _saveBackupToDevice,
                icon: const Icon(Icons.save_alt, size: 18),
                label: const Text('Сохранить в память'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _backupBusy ? null : _importBackup,
                icon: const Icon(Icons.file_download_outlined, size: 18),
                label: const Text('Загрузить из памяти'),
              ),
              const SizedBox(height: 10),
              Text(
                'Совет: резервную копию можно отправить своему тренеру или ИИ — '
                'обсудить питание, сон, тренировки и динамику. Для '
                'восстановления после сбоя используйте облачный бэкап. '
                'Доступ ко всем файлам не запрашивается — Android даёт выбрать '
                'папку или файл через системный picker.',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Section(
          title: 'Облачный бэкап',
          subtitle:
              'Копия базы в WebDAV или выбранную папку — Google Drive, '
              'Downloads, SD-карту или Nextcloud. JSON можно зашифровать '
              'паролем; API-ключ и пароли в файл не попадают.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    widget.settings.backupProvider == BackupProvider.none
                        ? Icons.cloud_off_outlined
                        : Icons.cloud_done_outlined,
                    size: 20,
                    color: widget.settings.backupProvider == BackupProvider.none
                        ? theme.colorScheme.onSurfaceVariant
                        : theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.settings.backupProvider.label,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          widget.settings.backupLastAt == null
                              ? 'Бэкапов ещё не было'
                              : 'Последний: '
                                    '${formatShortDay(widget.settings.backupLastAt!)}, '
                                    '${formatClock(widget.settings.backupLastAt!)}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const BackupSettingsScreen(),
                  ),
                ),
                icon: const Icon(Icons.cloud_outlined, size: 18),
                label: const Text('Настроить бэкап'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Section(
          title: 'Память тренера',
          subtitle:
              'Факты, которые тренер помнит между разговорами: ограничения, '
              'вкусы, график, инвентарь и цели. Хранятся только на телефоне.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.psychology_alt_outlined,
                    size: 20,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      memoryCount == 0
                          ? 'Память пока пуста'
                          : '$memoryCount факт(ов) в памяти',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    'до 80',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const CoachMemoryScreen(),
                  ),
                ),
                icon: const Icon(Icons.memory, size: 18),
                label: const Text('Открыть память'),
              ),
              if (memoryCount > 0) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _clearMemory,
                  icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                  label: const Text('Очистить всю память'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Section(
          title: 'Календарь',
          subtitle:
              'Тренер видит встречи и смены, ставит тренировки в свободное '
              'время и может добавлять событие с напоминанием.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    widget.settings.calendarEnabled
                        ? Icons.event_available
                        : Icons.event_busy_outlined,
                    size: 20,
                    color: widget.settings.calendarEnabled
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.settings.calendarEnabled
                          ? 'Подключён: ${widget.settings.calendarName ?? 'календарь'}'
                          : 'Календарь не подключён',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const CalendarSettingsScreen(),
                  ),
                ),
                icon: const Icon(Icons.calendar_month_outlined, size: 18),
                label: const Text('Настроить календарь'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Section(
          title: 'Работа',
          subtitle:
              'Тренер ставит тренировки вне рабочего окна и учитывает '
              'формат: смены или 5/2.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<WorkPattern>(
                segments: [
                  for (final value in WorkPattern.values)
                    ButtonSegment(value: value, label: Text(value.label)),
                ],
                selected: {_workPattern},
                showSelectedIcon: false,
                onSelectionChanged: (values) =>
                    setState(() => _workPattern = values.first),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _workStart,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Начало',
                        suffixText: 'ч',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _workEnd,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Конец',
                        suffixText: 'ч',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Section(
          title: 'Оформление',
          child: SegmentedButton<AppThemePreference>(
            segments: [
              for (final value in AppThemePreference.values)
                ButtonSegment(value: value, label: Text(value.label)),
            ],
            selected: {widget.settings.themePreference},
            showSelectedIcon: false,
            onSelectionChanged: (values) {
              ref
                  .read(settingsControllerProvider.notifier)
                  .setTheme(values.first);
            },
          ),
        ),
        const SizedBox(height: 12),
        _Section(
          title: 'Виджет',
          subtitle:
              'Калории, шаги, вода и тренировка на главном экране. '
              'Обновляется при открытии приложения и после добавления еды.',
          child: FilledButton.tonalIcon(
            onPressed: _addWidget,
            icon: const Icon(Icons.widgets_outlined, size: 18),
            label: const Text('Добавить виджет'),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              _error!,
              style: TextStyle(color: theme.colorScheme.onErrorContainer),
            ),
          ),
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
              : const Icon(Icons.save_outlined, size: 20),
          label: Text(_saving ? 'Сохраняем…' : 'Сохранить настройки'),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 4,
          children: [
            TextButton(
              onPressed: () => showLicensePage(
                context: context,
                applicationName: 'neFitness',
                applicationVersion: '1.0.0',
                applicationLegalese:
                    '© 2026 nekabr\n'
                    'GNU General Public License v3.0 or later',
              ),
              child: const Text('Лицензии'),
            ),
            TextButton(
              onPressed: _saving
                  ? null
                  : () => ref
                        .read(settingsControllerProvider.notifier)
                        .resetPresetDefaults(),
              child: const Text('Сбросить модели пресета'),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text(
          'neFitness 1.0.0 · все данные в SQLite на устройстве. '
          'API-ключ не покидает телефон, кроме запросов к выбранному провайдеру. '
          '© 2026 nekabr, GPL-3.0-or-later.',
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, this.subtitle, required this.child});

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

class _ScheduleSummary extends ConsumerWidget {
  const _ScheduleSummary();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final today = ref.watch(scheduleTodayProvider);
    final upcoming =
        ref.watch(scheduleUpcomingProvider).asData?.value ?? const [];
    final type = today.asData?.value?.type;

    return Row(
      children: [
        Icon(
          type == null
              ? Icons.event_busy_outlined
              : type == WorkDayType.shift
              ? Icons.work_outline
              : Icons.weekend_outlined,
          size: 20,
          color: theme.colorScheme.primary,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                type == null
                    ? 'Сегодня без отметки'
                    : 'Сегодня: ${type.label.toLowerCase()}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                upcoming.isEmpty
                    ? 'График ещё не загружен'
                    : 'В графике ${upcoming.length} дн. вперёд',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
