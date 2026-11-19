import 'package:flutter/material.dart';

import '../../core/ai_presets.dart';
import '../../data/models/enums.dart';

Future<AiProviderPreset?> showProviderPickerSheet(
  BuildContext context, {
  required AiProviderPreset selected,
}) {
  return showModalBottomSheet<AiProviderPreset>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.88,
      child: _ProviderPickerSheet(selected: selected),
    ),
  );
}

class _ProviderPickerSheet extends StatefulWidget {
  const _ProviderPickerSheet({required this.selected});

  final AiProviderPreset selected;

  @override
  State<_ProviderPickerSheet> createState() => _ProviderPickerSheetState();
}

class _ProviderPickerSheetState extends State<_ProviderPickerSheet> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _search.text.trim().toLowerCase();
    final presets = AiPreset.all
        .where(
          (preset) =>
              query.isEmpty ||
              preset.preset.label.toLowerCase().contains(query) ||
              preset.baseUrl.toLowerCase().contains(query),
        )
        .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Провайдер',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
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
              hintText: 'Поиск: Google, Groq, Mistral…',
              prefixIcon: Icon(Icons.search, size: 20),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
            itemCount: presets.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final preset = presets[index];
              final isSelected = preset.preset == widget.selected;
              return ListTile(
                onTap: () => Navigator.of(context).pop(preset.preset),
                title: Text(
                  preset.preset.label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  preset.baseUrl.isEmpty
                      ? 'Свой OpenAI-совместимый endpoint'
                      : preset.baseUrl,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                trailing: isSelected
                    ? Icon(Icons.check, color: theme.colorScheme.primary)
                    : null,
              );
            },
          ),
        ),
      ],
    );
  }
}
