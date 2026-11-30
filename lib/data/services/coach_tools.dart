import 'dart:convert';

import '../db/app_database.dart';
import '../../core/day_key.dart';
import '../models/coach_memory.dart';
import '../models/enums.dart';

/// Инструменты, которые ИИ-тренер может вызывать для чтения локальных данных
/// и ведения долговременной памяти.
///
/// Профиль, вес, план и прочие важные изменения по-прежнему идут через
/// JSON-actions с подтверждением пользователя. Память — исключение: тренер
/// сохраняет факты сам, а пользователь может отредактировать или удалить их.
const List<Map<String, Object?>> coachToolDefinitions = [
  {
    'type': 'function',
    'function': {
      'name': 'get_profile',
      'description':
          'Профиль, цели, рабочее окно и названия тренировочных программ.',
      'parameters': {'type': 'object', 'properties': <String, Object?>{}},
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'get_measurements',
      'description': 'Последние замеры тела: вес, жир, мышцы, BMR.',
      'parameters': {
        'type': 'object',
        'properties': {
          'limit': {'type': 'integer', 'minimum': 1, 'maximum': 100},
        },
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'get_nutrition',
      'description':
          'КБЖУ по дням за период и (опционально) записи дневника за сегодня.',
      'parameters': {
        'type': 'object',
        'properties': {
          'days': {'type': 'integer', 'minimum': 1, 'maximum': 60},
          'include_entries': {'type': 'boolean'},
        },
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'get_health',
      'description':
          'Health Connect по дням: шаги, активные ккал, сон, тренировки.',
      'parameters': {
        'type': 'object',
        'properties': {
          'days': {'type': 'integer', 'minimum': 1, 'maximum': 60},
        },
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'get_workouts',
      'description':
          'Последние тренировки с подходами: упражнения, повторы, удержания.',
      'parameters': {
        'type': 'object',
        'properties': {
          'limit': {'type': 'integer', 'minimum': 1, 'maximum': 30},
        },
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'get_week_schedule',
      'description':
          'Недельное расписание тренировок, программы и корректировка на сегодня.',
      'parameters': {'type': 'object', 'properties': <String, Object?>{}},
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'get_shift_schedule',
      'description': 'График рабочих смен и выходных за прошлые и будущие дни.',
      'parameters': {
        'type': 'object',
        'properties': {
          'days': {'type': 'integer', 'minimum': 1, 'maximum': 60},
          'past_days': {
            'type': 'integer',
            'minimum': 0,
            'maximum': 60,
            'description': 'Сколько дней назад включить в ответ.',
          },
        },
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'get_calendar',
      'description':
          'События Android-календаря за прошлые и будущие дни: время, '
          'название, место, занятость. Используй, чтобы видеть, что было '
          'и что планируется, и не ставить тренировку на занятое время.',
      'parameters': {
        'type': 'object',
        'properties': {
          'days': {'type': 'integer', 'minimum': 1, 'maximum': 60},
          'past_days': {
            'type': 'integer',
            'minimum': 0,
            'maximum': 60,
            'description': 'Сколько дней назад включить в ответ.',
          },
        },
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'search_foods',
      'description': 'Поиск продуктов в локальной библиотеке по названию.',
      'parameters': {
        'type': 'object',
        'properties': {
          'query': {'type': 'string'},
          'limit': {'type': 'integer', 'minimum': 1, 'maximum': 30},
        },
        'required': ['query'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'remember_fact',
      'description':
          'Сохранить или перезаписать долговременный факт о пользователе. '
          'Используй для устойчивых вещей: травмы и ограничения, вкусы, '
          'режим дня, работа, инвентарь, привычки, цели. Один и тот же key '
          'перезаписывает старое значение, поэтому не создавай дубли.',
      'parameters': {
        'type': 'object',
        'properties': {
          'key': {
            'type': 'string',
            'description':
                'Короткий стабильный ключ на латинице или кириллице: '
                'knee, food_dislikes, work_schedule, sleep_habits.',
          },
          'category': {
            'type': 'string',
            'enum': [
              'profile',
              'health',
              'food',
              'training',
              'work',
              'goals',
              'life',
              'other',
            ],
          },
          'value': {
            'type': 'string',
            'description': 'Факт в 1–3 предложениях, без воды.',
          },
        },
        'required': ['key', 'category', 'value'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'forget_fact',
      'description': 'Удалить устаревший или неверный факт из памяти по key.',
      'parameters': {
        'type': 'object',
        'properties': {
          'key': {'type': 'string'},
        },
        'required': ['key'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'get_memory',
      'description':
          'Полная память тренера. Обычно уже есть в контексте; вызывай, если '
          'дайджест обрезан или нужно проверить точную формулировку.',
      'parameters': {'type': 'object', 'properties': <String, Object?>{}},
    },
  },
];

/// Выполняет инструменты поверх локальной SQLite.
class CoachToolbox {
  CoachToolbox(this._db);

  final AppDatabase _db;

  Future<String> run(String name, Map<String, dynamic> arguments) async {
    try {
      final result = switch (name) {
        'get_profile' => await _profile(),
        'get_measurements' => await _measurements(arguments),
        'get_nutrition' => await _nutrition(arguments),
        'get_health' => await _health(arguments),
        'get_workouts' => await _workouts(arguments),
        'get_week_schedule' => await _weekSchedule(),
        'get_shift_schedule' => await _shiftSchedule(arguments),
        'get_calendar' => await _calendar(arguments),
        'search_foods' => await _searchFoods(arguments),
        'remember_fact' => await _rememberFact(arguments),
        'forget_fact' => await _forgetFact(arguments),
        'get_memory' => await _memory(),
        _ => {'error': 'Неизвестный инструмент: $name'},
      };
      return jsonEncode(result);
    } catch (error) {
      return jsonEncode({'error': 'Ошибка инструмента $name: $error'});
    }
  }

  Future<Map<String, Object?>> _profile() async {
    final profile = await _db.profile.get();
    final settings = await _db.settings.getOrCreate();
    final programs = await _db.workoutPlans.programNames();
    return {
      'profile': profile == null
          ? null
          : {
              'sex': profile.sex.code,
              'age': profile.ageAt(DateTime.now()),
              'height_cm': profile.heightCm,
              'activity_factor': profile.activityFactor,
              'target_deficit_kcal': profile.targetDeficitKcal,
              'protein_g_per_kg': profile.proteinGPerKg,
              'manual_bmr_kcal': profile.manualBmrKcal,
            },
      'work': {
        'pattern': settings.workPattern.code,
        'start_hour': settings.workStartHour,
        'end_hour': settings.workEndHour,
      },
      'programs': programs,
      'today': todayKey(),
    };
  }

  Future<Map<String, Object?>> _measurements(Map<String, dynamic> args) async {
    final limit = _int(args['limit'], 20, 1, 100);
    final items = await _db.measurements.recent(limit: limit);
    return {
      'items': [
        for (final item in items)
          {
            'date': item.measuredAt.toIso8601String(),
            'weight_kg': item.weightKg,
            'body_fat_pct': item.bodyFatPct,
            'muscle_mass_kg': item.muscleMassKg,
            'bmr_kcal': item.bmrKcal,
            'source': item.source.code,
          },
      ],
    };
  }

  Future<Map<String, Object?>> _nutrition(Map<String, dynamic> args) async {
    final days = _int(args['days'], 7, 1, 60);
    final includeEntries = args['include_entries'] == true;
    final today = todayKey();
    final from = shiftDay(today, -(days - 1));
    final totals = await _db.entries.totalsForRange(from, today);

    final result = <String, Object?>{
      'water_ml_today': (await _db.entries.waterMlForDay(today)).round(),
      'totals_by_day': [
        for (final day in totals)
          {
            'day': day.day,
            'kcal': day.totals.kcal.round(),
            'protein_g': day.totals.proteinG.round(),
            'fat_g': day.totals.fatG.round(),
            'carbs_g': day.totals.carbsG.round(),
            'entries': day.entryCount,
          },
      ],
    };

    if (includeEntries) {
      final entries = await _db.entries.forDay(today);
      result['today_entries'] = [
        for (final entry in entries)
          {
            'time': entry.consumedAt.toIso8601String(),
            'meal': entry.mealType.code,
            'name': entry.name,
            'grams': entry.grams,
            'volume_ml': entry.isDrink ? entry.volumeMl : null,
            'drink_kind': entry.drinkKind?.code,
            'kcal': entry.facts.kcal.round(),
            'protein_g': entry.facts.proteinG.round(),
          },
      ];
    }
    return result;
  }

  Future<Map<String, Object?>> _health(Map<String, dynamic> args) async {
    final days = _int(args['days'], 7, 1, 60);
    final items = await _db.health.recent(limit: days);
    return {
      'items': [
        for (final day in items)
          {
            'day': day.day,
            'steps': day.steps,
            'active_kcal': day.activeKcal.round(),
            'sleep_minutes': day.sleepMinutes,
            'sleep_start': day.sleepStart?.toIso8601String(),
            'sleep_end': day.sleepEnd?.toIso8601String(),
            'workouts': day.workoutCount,
            'workout_minutes': day.workoutMinutes,
          },
      ],
    };
  }

  Future<Map<String, Object?>> _workouts(Map<String, dynamic> args) async {
    final limit = _int(args['limit'], 5, 1, 30);
    final sessions = await _db.workouts.recentSessions(limit: limit);
    final result = <Map<String, Object?>>[];
    for (final session in sessions) {
      final logs = await _db.workouts.logsForSession(session.id!);
      result.add({
        'day': session.day,
        'program': session.programDay,
        'duration_sec': session.durationSec,
        'finished': session.isFinished,
        'sets': [
          for (final log in logs.where((value) => value.completed))
            {
              'exercise': log.exerciseKey,
              'set': log.setIndex,
              'reps': log.reps,
              'hold_seconds': log.holdSeconds,
            },
        ],
      });
    }
    return {'items': result};
  }

  Future<Map<String, Object?>> _weekSchedule() async {
    final week = await _db.workoutPlans.week();
    final programs = await _db.workoutPlans.programNames();
    final override = await _db.workoutPlans.overrideFor(todayKey());
    final note = await _db.workoutPlans.coachNoteFor(todayKey());
    final sessions = await _db.workouts.recentSessions(limit: 7);
    return {
      'programs': programs,
      'week': [
        for (final day in week)
          {'weekday': day.weekday, 'program': day.programDay},
      ],
      'recent_sessions': [
        for (final session in sessions)
          {
            'day': session.day,
            'program': session.programDay,
            'finished': session.isFinished,
            'duration_sec': session.durationSec,
          },
      ],
      'today_override': override == null
          ? null
          : {
              'program': override.programId,
              'date': override.date,
              'items': [
                for (final item in override.items)
                  {'name': item.name, 'sets': item.sets},
              ],
            },
      'today_note': note,
    };
  }

  Future<Map<String, Object?>> _shiftSchedule(Map<String, dynamic> args) async {
    final settings = await _db.settings.getOrCreate();
    if (settings.calendarEnabled && settings.useCalendarShifts) {
      return {
        'source': 'calendar',
        'items': <Object?>[],
        'hint': 'Смены берутся из Android-календаря. Используй get_calendar.',
      };
    }
    final days = _int(args['days'], 14, 1, 60);
    final past = _int(args['past_days'], 7, 0, 60);
    final today = todayKey();
    final items = await _db.schedule.between(
      shiftDay(today, -past),
      shiftDay(today, days - 1),
    );
    return {
      'items': [
        for (final day in items) {'date': day.date, 'type': day.type.code},
      ],
    };
  }

  Future<Map<String, Object?>> _searchFoods(Map<String, dynamic> args) async {
    final query = args['query']?.toString() ?? '';
    final limit = _int(args['limit'], 10, 1, 30);
    final products = query.trim().isEmpty
        ? await _db.products.recent(limit: limit)
        : await _db.products.search(query, limit: limit);
    return {
      'items': [
        for (final product in products)
          {
            'name': product.name,
            'brand': product.brand,
            'kcal_100g': product.per100.kcal.round(),
            'protein_100g': product.per100.proteinG.round(),
            'default_grams': product.defaultGrams,
          },
      ],
    };
  }

  Future<Map<String, Object?>> _calendar(Map<String, dynamic> args) async {
    final settings = await _db.settings.getOrCreate();
    if (!settings.calendarEnabled) {
      return {
        'enabled': false,
        'items': <Object?>[],
        'hint': 'Пользователь ещё не подключил календарь в настройках.',
      };
    }
    final days = _int(args['days'], 7, 1, 60);
    final past = _int(args['past_days'], 7, 0, 60);
    final today = todayKey();
    final from = dayStart(shiftDay(today, -past));
    final to = dayStart(shiftDay(today, days - 1)).add(const Duration(days: 1));
    final events = await _db.calendar.between(from, to);
    return {
      'enabled': true,
      'items': [
        for (final event in events)
          {
            'date': dayKey(event.startAt),
            'start': event.startAt.toIso8601String(),
            'end': event.endAt.toIso8601String(),
            'all_day': event.allDay,
            'title': event.title,
            'calendar': event.calendarName,
            'location': event.location,
            'availability': event.availability,
          },
      ],
    };
  }

  Future<Map<String, Object?>> _rememberFact(Map<String, dynamic> args) async {
    final key = args['key']?.toString().trim() ?? '';
    final value = args['value']?.toString().trim() ?? '';
    if (key.isEmpty || value.isEmpty) {
      return {'error': 'Для запоминания нужны key и value'};
    }
    final saved = await _db.memories.save(
      key: key,
      category: args['category']?.toString() ?? 'other',
      value: value,
    );
    return {
      'saved': true,
      'key': saved.key,
      'category': saved.category.code,
      'total': await _db.memories.count(),
      'note': 'Факт сохранён. При изменении используй тот же key.',
    };
  }

  Future<Map<String, Object?>> _forgetFact(Map<String, dynamic> args) async {
    final key = args['key']?.toString().trim() ?? '';
    if (key.isEmpty) return {'error': 'Не указан key'};
    final deleted = await _db.memories.deleteByKey(key);
    return {
      'deleted': deleted > 0,
      'key': key,
      'total': await _db.memories.count(),
    };
  }

  Future<Map<String, Object?>> _memory() async {
    final items = await _db.memories.all();
    return {
      'items': [
        for (final item in items)
          {
            'key': item.key,
            'category': item.category.code,
            'value': item.value,
            'updated_at': item.updatedAt.toIso8601String(),
            'source': item.source,
          },
      ],
      'limit': CoachMemory.maxEntries,
    };
  }

  int _int(Object? value, int fallback, int min, int max) {
    if (value is num) return value.toInt().clamp(min, max);
    if (value is String) {
      final parsed = int.tryParse(value);
      if (parsed != null) return parsed.clamp(min, max);
    }
    return fallback;
  }
}

/// Хелпер для типов дней в контексте (не используется в JSON — только для
/// читаемости кода).
extension WorkDayTypeX on WorkDayType {
  bool get isRest => this == WorkDayType.dayOff;
}
