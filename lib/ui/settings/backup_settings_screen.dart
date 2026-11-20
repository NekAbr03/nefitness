import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/cloud_backup_file.dart';
import '../../data/models/enums.dart';
import '../../data/services/cloud_credentials_store.dart';
import '../../providers/backup_providers.dart';
import '../../providers/settings_providers.dart';
import '../common/format.dart';

/// Облачные бэкапы: WebDAV, шифрование и восстановление.
class BackupSettingsScreen extends ConsumerStatefulWidget {
  const BackupSettingsScreen({super.key});

  @override
  ConsumerState<BackupSettingsScreen> createState() =>
      _BackupSettingsScreenState();
}

class _BackupSettingsScreenState extends ConsumerState<BackupSettingsScreen> {
  final _url = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _encryption = TextEditingController();
  bool _loaded = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCredentials();
  }

  Future<void> _loadCredentials() async {
    final store = ref.read(cloudCredentialsProvider);
    final credentials = await store.readWebDav();
    final encryption = await store.readBackupPassword();
    if (!mounted) return;
    setState(() {
      _url.text = credentials.url;
      _username.text = credentials.username;
      _password.text = credentials.password;
      _encryption.text = encryption ?? '';
      _loaded = true;
    });
  }

  @override
  void dispose() {
    _url.dispose();
    _username.dispose();
    _password.dispose();
    _encryption.dispose();
    super.dispose();
  }

  Future<void> _run(Future<String?> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final message = await action();
      if (!mounted) return;
      if (message != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  WebDavCredentials get _credentials => WebDavCredentials(
    url: _url.text.trim(),
    username: _username.text.trim(),
    password: _password.text,
  );

  Future<void> _saveWebDav() async {
    final credentials = _credentials;
    if (!credentials.url.startsWith('http')) {
      setState(() => _error = 'URL должен начинаться с http:// или https://');
      return;
    }
    if (!credentials.isComplete) {
      setState(() => _error = 'Заполните URL, логин и пароль WebDAV');
      return;
    }
    await _run(() async {
      await ref.read(backupActionsProvider).saveWebDav(credentials);
      await ref
          .read(settingsControllerProvider.notifier)
          .updateWith(
            (settings) =>
                settings.copyWith(backupProvider: BackupProvider.webdav),
          );
      return 'Реквизиты WebDAV сохранены';
    });
  }

  Future<void> _testWebDav() async {
    await _run(() async {
      await ref.read(backupActionsProvider).testWebDav(_credentials);
      return 'WebDAV отвечает, папка доступна';
    });
  }

  Future<void> _saveEncryption() async {
    final password = _encryption.text.trim();
    await _run(() async {
      await ref.read(backupActionsProvider).saveEncryptionPassword(password);
      return password.isEmpty
          ? 'Пароль шифрования удалён'
          : 'Пароль шифрования сохранён в Keystore';
    });
  }

  Future<void> _clearEncryption() async {
    _encryption.clear();
    await _run(() async {
      await ref.read(backupActionsProvider).saveEncryptionPassword(null);
      return 'Новые бэкапы будут без шифрования';
    });
  }

  Future<void> _uploadNow() async {
    await _run(() async {
      final name = await ref.read(backupActionsProvider).uploadNow();
      return 'Загружено: $name';
    });
  }

  Future<void> _pickFolder() async {
    await _run(() async {
      final name = await ref.read(backupActionsProvider).pickFolder();
      if (name == null) return null;
      return 'Папка выбрана: $name';
    });
  }

  Future<void> _disconnectFolder() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Отключить папку?'),
        content: const Text(
          'Приложение забудет доступ к выбранной папке. Созданные бэкапы '
          'останутся на месте.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Отключить'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _run(() async {
      await ref.read(backupActionsProvider).disconnectFolder();
      return 'Папка отключена';
    });
  }

  Future<void> _restore(CloudBackupFile file) async {
    String? password;
    if (file.name.endsWith('.nefbackup')) {
      password = await showDialog<String>(
        context: context,
        builder: (context) => _PasswordDialog(fileName: file.name),
      );
      if (password == null) return;
    }
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Восстановить бэкап?'),
        content: Text(
          'Все текущие данные (дневник, замеры, тренировки, чат, память, '
          'календарь) будут заменены содержимым файла ${file.name}. '
          'API-ключ и облачные пароли останутся прежними.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Восстановить'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _run(() async {
      await ref.read(backupActionsProvider).restore(file, password: password);
      return 'Бэкап восстановлен';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = ref.watch(settingsControllerProvider);
    final files = ref.watch(backupFilesProvider);
    final hasPassword = ref.watch(encryptionPasswordProvider).asData?.value;
    final settingsValue = settings.asData?.value;
    final folder = ref.watch(folderLocationProvider).asData?.value;

    return Scaffold(
      appBar: AppBar(title: const Text('Облачный бэкап')),
      body: !_loaded || settingsValue == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Копия базы в облаке',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Выгружается весь JSON базы: питание, замеры, '
                          'тренировки, чат, память тренера, календарь и '
                          'настройки. API-ключ и пароли не входят. '
                          'С паролем шифрования файл уходит как AES-256-GCM.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'WebDAV',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Яндекс.Диск, Nextcloud, Synology, ownCloud. '
                          'Для Яндекс.Диска создайте пароль приложения.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _url,
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'URL папки',
                            hintText: 'https://webdav.yandex.ru/nefitness/',
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _username,
                          autocorrect: false,
                          decoration: const InputDecoration(labelText: 'Логин'),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _password,
                          obscureText: true,
                          autocorrect: false,
                          enableSuggestions: false,
                          decoration: const InputDecoration(
                            labelText: 'Пароль приложения',
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.tonalIcon(
                                onPressed: _busy ? null : _saveWebDav,
                                icon: const Icon(Icons.save_outlined, size: 18),
                                label: const Text('Сохранить'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _busy ? null : _testWebDav,
                                icon: const Icon(
                                  Icons.wifi_tethering,
                                  size: 18,
                                ),
                                label: const Text('Проверить'),
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 28),
                        Text(
                          'Шифрование',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          hasPassword != null && hasPassword.isNotEmpty
                              ? 'Пароль задан: новые бэкапы шифруются. '
                                    'Он хранится в Android Keystore.'
                              : 'Пароль не задан: бэкапы уходят обычным JSON. '
                                    'Лучше задать пароль — файл содержит данные '
                                    'о здоровье.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _encryption,
                          obscureText: true,
                          autocorrect: false,
                          enableSuggestions: false,
                          decoration: const InputDecoration(
                            labelText: 'Пароль шифрования',
                            helperText:
                                'Не хранится в бэкапе. Запомните его: без него '
                                'файл не восстановить.',
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _busy ? null : _saveEncryption,
                                icon: const Icon(Icons.lock_outline, size: 18),
                                label: const Text('Сохранить пароль'),
                              ),
                            ),
                            if (hasPassword != null &&
                                hasPassword.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              TextButton(
                                onPressed: _busy ? null : _clearEncryption,
                                child: const Text('Убрать'),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Папка на устройстве или в облаке',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Chip(
                              visualDensity: VisualDensity.compact,
                              avatar: Icon(
                                folder == null
                                    ? Icons.folder_off_outlined
                                    : Icons.folder,
                                size: 16,
                              ),
                              label: Text(
                                folder == null ? 'не выбрана' : 'выбрана',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Выберите папку в Downloads, Google Drive, Nextcloud '
                          'или на SD-карте. Приложение получит доступ только к '
                          'этой папке и будет писать туда свои бэкапы. Доступ ко '
                          'всем файлам не нужен.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.4,
                          ),
                        ),
                        if (folder != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            'Текущая папка: ${folder.name}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        if (folder == null)
                          FilledButton.icon(
                            onPressed: _busy ? null : _pickFolder,
                            icon: _busy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.folder_open, size: 18),
                            label: const Text('Выбрать папку'),
                          )
                        else ...[
                          if (settingsValue.backupProvider !=
                              BackupProvider.folder)
                            FilledButton.tonalIcon(
                              onPressed: _busy
                                  ? null
                                  : () => _run(() async {
                                      await ref
                                          .read(backupActionsProvider)
                                          .setProvider(BackupProvider.folder);
                                      return 'Выбрана папка для бэкапов';
                                    }),
                              icon: const Icon(Icons.folder_outlined, size: 18),
                              label: const Text('Использовать папку'),
                            ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _busy ? null : _pickFolder,
                                  icon: const Icon(
                                    Icons.drive_file_move_outline,
                                    size: 18,
                                  ),
                                  label: const Text('Сменить'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _busy ? null : _disconnectFolder,
                                  icon: const Icon(Icons.logout, size: 18),
                                  label: const Text('Отключить'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Расписание',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Автобэкап раз в день'),
                          subtitle: Text(
                            settingsValue.backupLastAt == null
                                ? 'Ещё не загружали'
                                : 'Последний: '
                                      '${formatShortDay(settingsValue.backupLastAt!)}, '
                                      '${formatClock(settingsValue.backupLastAt!)}',
                          ),
                          value: settingsValue.backupAuto,
                          onChanged: _busy
                              ? null
                              : (value) => _run(() async {
                                  await ref
                                      .read(backupActionsProvider)
                                      .setAuto(value);
                                  return value
                                      ? 'Автобэкап включён'
                                      : 'Автобэкап выключен';
                                }),
                        ),
                        DropdownButtonFormField<int>(
                          initialValue: settingsValue.backupKeep,
                          decoration: const InputDecoration(
                            labelText: 'Хранить последних файлов',
                          ),
                          items: const [
                            DropdownMenuItem(value: 3, child: Text('3')),
                            DropdownMenuItem(value: 7, child: Text('7')),
                            DropdownMenuItem(value: 14, child: Text('14')),
                            DropdownMenuItem(value: 30, child: Text('30')),
                          ],
                          onChanged: _busy
                              ? null
                              : (value) {
                                  if (value != null) {
                                    _run(() async {
                                      await ref
                                          .read(backupActionsProvider)
                                          .setKeep(value);
                                      return null;
                                    });
                                  }
                                },
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: _busy ? null : _uploadNow,
                          icon: _busy
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.cloud_upload_outlined),
                          label: Text(_busy ? 'Работаем…' : 'Загрузить сейчас'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Файлы в облаке',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        files.when(
                          loading: () => const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: LinearProgressIndicator(),
                          ),
                          error: (error, stackTrace) => Text(
                            '$error',
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                          data: (value) => value.isEmpty
                              ? Text(
                                  settingsValue.backupProvider ==
                                          BackupProvider.none
                                      ? 'Облако не выбрано или файлов пока нет.'
                                      : 'Пока нет файлов. Проверьте доступ к '
                                            '${settingsValue.backupProvider == BackupProvider.folder ? 'выбранной папке' : 'WebDAV'}.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                )
                              : Column(
                                  children: [
                                    for (final file in value)
                                      ListTile(
                                        contentPadding: EdgeInsets.zero,
                                        leading: Icon(
                                          file.name.endsWith('.nefbackup')
                                              ? Icons.lock_outline
                                              : Icons.description_outlined,
                                        ),
                                        title: Text(
                                          file.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        subtitle: Text(
                                          '${_formatSize(file.size)}'
                                          '${file.modified == null ? '' : ' · ${formatShortDay(file.modified!)}, ${formatClock(file.modified!)}'}',
                                        ),
                                        trailing: IconButton(
                                          tooltip: 'Восстановить',
                                          onPressed: _busy
                                              ? null
                                              : () => _restore(file),
                                          icon: const Icon(
                                            Icons.restore_outlined,
                                          ),
                                        ),
                                        onTap: _busy
                                            ? null
                                            : () => _restore(file),
                                      ),
                                  ],
                                ),
                        ),
                      ],
                    ),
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
                      style: TextStyle(
                        color: theme.colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  String _formatSize(int bytes) {
    if (bytes <= 0) return 'размер неизвестен';
    if (bytes < 1024) return '$bytes Б';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} КБ';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} МБ';
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.fileName});

  final String fileName;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Пароль бэкапа'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Файл ${widget.fileName} зашифрован. Введите пароль, который '
            'задавали при загрузке.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Пароль'),
            onSubmitted: (_) => Navigator.of(context).pop(_controller.text),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Расшифровать'),
        ),
      ],
    );
  }
}
