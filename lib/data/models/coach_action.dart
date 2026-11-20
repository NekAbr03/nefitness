import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Действие, которое ИИ-тренер предлагает применить к приложению.
@immutable
class CoachAction {
  const CoachAction({required this.type, required this.data});

  final String type;
  final Map<String, Object?> data;

  factory CoachAction.fromJson(Map<String, dynamic> json) {
    final copy = Map<String, Object?>.from(json);
    final type = copy.remove('type')?.toString() ?? 'unknown';
    return CoachAction(type: type, data: copy);
  }

  Map<String, Object?> toJson() => {'type': type, ...data};

  String get label {
    switch (type) {
      case 'set_weight':
        final weight = data['weight_kg'];
        final fat = data['body_fat_pct'];
        return 'Записать вес ${weight ?? '—'} кг'
            '${fat == null ? '' : ', жир $fat%'}';
      case 'update_week':
        return 'Обновить расписание недели';
      case 'update_program':
        return 'Заменить программу ${data['program'] ?? ''}';
      case 'update_today':
        return 'Скорректировать тренировку на сегодня';
      case 'save_memory':
        return 'Запомнить: ${data['value'] ?? data['key'] ?? ''}';
      case 'add_calendar_event':
        return 'В календарь: ${data['title'] ?? 'событие'} '
            '${data['date'] ?? ''} ${data['start_time'] ?? ''}';
      default:
        return 'Действие: $type';
    }
  }

  static List<CoachAction> listFromJson(Object? value) {
    if (value is! List) return const [];
    final actions = <CoachAction>[];
    for (final item in value) {
      if (item is Map<String, dynamic>) {
        actions.add(CoachAction.fromJson(item));
      } else if (item is Map) {
        actions.add(CoachAction.fromJson(item.cast<String, dynamic>()));
      }
    }
    return actions;
  }

  static String? encodeList(List<CoachAction> actions) {
    if (actions.isEmpty) return null;
    return jsonEncode(actions.map((action) => action.toJson()).toList());
  }

  static List<CoachAction> decodeList(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      return listFromJson(decoded);
    } catch (_) {
      return const [];
    }
  }
}

/// Ответ тренера: markdown-текст и необязательные действия.
@immutable
class CoachReply {
  const CoachReply({required this.text, this.actions = const []});

  final String text;
  final List<CoachAction> actions;
}
