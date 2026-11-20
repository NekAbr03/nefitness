import 'package:flutter/foundation.dart';

import 'map_codec.dart';

/// Категория долговременной памяти тренера. Нужна только для группировки
/// в интерфейсе и компактного дайджеста в промпте.
enum CoachMemoryCategory {
  profile('profile', 'Профиль'),
  health('health', 'Здоровье'),
  food('food', 'Питание'),
  training('training', 'Тренировки'),
  work('work', 'Работа'),
  goals('goals', 'Цели'),
  life('life', 'Жизнь'),
  other('other', 'Другое');

  const CoachMemoryCategory(this.code, this.label);

  final String code;
  final String label;

  static CoachMemoryCategory fromCode(String? code) {
    final normalized = code?.trim().toLowerCase();
    for (final value in values) {
      if (value.code == normalized) return value;
    }
    return CoachMemoryCategory.other;
  }
}

/// Один факт, который тренер запомнил о пользователе.
///
/// Ключ стабилен: повторное сохранение с тем же ключом перезаписывает факт,
/// а не добавляет дубль. Поэтому память остаётся актуальной и маленькой.
@immutable
class CoachMemory {
  const CoachMemory({
    this.id,
    required this.key,
    required this.category,
    required this.value,
    required this.createdAt,
    required this.updatedAt,
    this.source = 'coach',
  });

  /// Ограничения, чтобы память не превратилась в гигабайты.
  static const int maxEntries = 80;
  static const int maxValueLength = 2000;
  static const int digestMaxChars = 3200;

  final int? id;
  final String key;
  final CoachMemoryCategory category;
  final String value;
  final String source;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Человекочитаемое название факта: `knee_pain` → `Knee pain`.
  String get title {
    final text = key.replaceAll(RegExp(r'[_-]+'), ' ').trim();
    if (text.isEmpty) return key;
    return text[0].toUpperCase() + text.substring(1);
  }

  /// Нормализует ключ, чтобы «Колено», «колено» и «knee pain» не плодили
  /// разные записи. Латиница и кириллица сохраняются как есть.
  static String normalizeKey(String raw) {
    var key = raw.trim().toLowerCase();
    key = key.replaceAll(RegExp(r'[^a-zа-яё0-9]+'), '_');
    key = key.replaceAll(RegExp(r'^_+|_+$'), '');
    if (key.length > 64) key = key.substring(0, 64);
    return key;
  }

  CoachMemory copyWith({
    int? id,
    String? key,
    CoachMemoryCategory? category,
    String? value,
    String? source,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return CoachMemory(
      id: id ?? this.id,
      key: key ?? this.key,
      category: category ?? this.category,
      value: value ?? this.value,
      source: source ?? this.source,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap({bool includeId = false}) => {
    if (includeId && id != null) 'id': id,
    'key': key,
    'category': category.code,
    'value': value,
    'source': source,
    'created_at': dateToMs(createdAt),
    'updated_at': dateToMs(updatedAt),
  };

  factory CoachMemory.fromMap(Map<String, Object?> map) {
    return CoachMemory(
      id: intOrNull(map['id']),
      key: stringOrNull(map['key']) ?? '',
      category: CoachMemoryCategory.fromCode(stringOrNull(map['category'])),
      value: stringOrNull(map['value']) ?? '',
      source: stringOrNull(map['source']) ?? 'coach',
      createdAt: dateFrom(map['created_at']),
      updatedAt: dateFrom(map['updated_at']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CoachMemory &&
          other.id == id &&
          other.key == key &&
          other.category == category &&
          other.value == value &&
          other.source == source &&
          other.createdAt == createdAt &&
          other.updatedAt == updatedAt;

  @override
  int get hashCode =>
      Object.hash(id, key, category, value, source, createdAt, updatedAt);
}
