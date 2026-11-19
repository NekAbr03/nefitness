import 'dart:convert';

import '../db/app_database.dart';
import '../../core/day_key.dart';
import '../models/enums.dart';

/// Инструменты, которые ИИ-тренер может вызывать для чтения локальных данных.
///
/// Это read-only доступ: действия (запись веса, изменение плана) идут отдельно,
/// через JSON-actions с подтверждением пользователя.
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
      'description': 'График рабочих смен и выходных на ближайшие дни.',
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
        'search_foods' => await _searchFoods(arguments),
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
    return {
      'programs': programs,
      'week': [
        for (final day in week)
          {'weekday': day.weekday, 'program': day.programDay},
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
    final days = _int(args['days'], 14, 1, 60);
    final today = todayKey();
    final items = await _db.schedule.between(today, shiftDay(today, days - 1));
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
