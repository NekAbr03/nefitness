import 'package:flutter/foundation.dart';

/// Модель, полученная из `GET {baseUrl}/models` провайдера.
@immutable
class AiModelInfo {
  const AiModelInfo({
    required this.id,
    this.name,
    this.contextLength,
    this.supportsImages = false,
    this.isFree = false,
    this.promptPricePerMillion,
    this.completionPricePerMillion,
  });

  final String id;
  final String? name;
  final int? contextLength;
  final bool supportsImages;

  /// Для OpenRouter считаем по pricing; у Groq бесплатный тариф, но флаг
  /// выставляется только для известных бесплатных семейств.
  final bool isFree;

  /// Цена в долларах за 1M токенов (если провайдер её отдаёт).
  final double? promptPricePerMillion;
  final double? completionPricePerMillion;

  String get title => (name == null || name!.trim().isEmpty) ? id : name!;

  String get priceLabel {
    if (isFree) return 'бесплатно';
    if (promptPricePerMillion == null && completionPricePerMillion == null) {
      return 'цена не указана';
    }
    final prompt = promptPricePerMillion == null
        ? '—'
        : r'$' + promptPricePerMillion!.toStringAsFixed(2);
    final completion = completionPricePerMillion == null
        ? '—'
        : r'$' + completionPricePerMillion!.toStringAsFixed(2);
    return '$prompt / $completion за 1M';
  }

  String get contextLabel {
    final length = contextLength;
    if (length == null || length <= 0) return '';
    if (length >= 1000000) return '${(length / 1000000).toStringAsFixed(1)}M';
    if (length >= 1000) return '${(length / 1000).round()}K';
    return '$length';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AiModelInfo &&
          other.id == id &&
          other.name == name &&
          other.contextLength == contextLength &&
          other.supportsImages == supportsImages &&
          other.isFree == isFree &&
          other.promptPricePerMillion == promptPricePerMillion &&
          other.completionPricePerMillion == completionPricePerMillion;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    contextLength,
    supportsImages,
    isFree,
    promptPricePerMillion,
    completionPricePerMillion,
  );
}
