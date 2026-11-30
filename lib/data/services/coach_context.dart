import 'package:collection/collection.dart';

import '../../core/day_key.dart';
import '../../core/energy.dart';
import '../db/app_database.dart';
import '../models/daily_nutrition_totals.dart';
import '../models/enums.dart';
import '../models/calendar_event.dart';
import '../models/measurement.dart';
import '../models/user_profile.dart';
import '../models/workout_week_day.dart';

/// Собирает компактную сводку из локальной базы для системного промпта тренера.
///
/// Всё читается из SQLite: Health Connect уже синхронизирован в `health_days`,
/// поэтому отдельный запрос к часам здесь не нужен.
class CoachContextBuilder {
  CoachContextBuilder(this._db);

  final AppDatabase _db;

  Future<String> build({String? day}) async {
    final key = day ?? todayKey();
    final buffer = StringBuffer();

    final profile = await _db.profile.get();
    final settings = await _db.settings.getOrCreate();
    final measurement = await _db.measurements.latest();
    final healthDays = await _db.health.recent(limit: 7);
    final lastSleep = await _db.health.latestWithSleep();
    final totals = await _db.entries.totalsForDay(key);
    final weekTotals = await _db.entries.totalsForRange(shiftDay(key, -6), key);
    final schedule = await _db.schedule.between(
      shiftDay(key, -7),
      shiftDay(key, 7),
    );
    final sessions = await _db.workouts.recentSessions(limit: 7);
    final memory = await _db.memories.digest();
    final catalog = await _db.workoutPlans.catalog();
    final exerciseNames = {
      for (final exercise in catalog) exercise.key: exercise.name,
    };
    final calendarEvents = settings.calendarEnabled
        ? await _db.calendar.between(
            dayStart(key).subtract(const Duration(days: 7)),
            dayStart(key).add(const Duration(days: 8)),
          )
        : const <CalendarEvent>[];

    buffer.writeln('Дата: $key');
    buffer.writeln('Долговременная память о пользователе:');
    buffer.writeln(memory);

    final pattern = settings.workPattern;
    buffer.writeln(
      'Работа: ${pattern.label.toLowerCase()}, '
      '${settings.workStartHour}:00–${settings.workEndHour}:00. '
      'Тренировки лучше ставить вне этого окна.',
    );

    if (profile != null) {
      final age = profile.ageAt(DateTime.now());
      buffer.writeln(
        'Профиль: ${profile.sex.label.toLowerCase()}, '
        '${age == null ? 'возраст не указан' : '$age лет'}, '
        'рост ${profile.heightCm?.toStringAsFixed(0) ?? '—'} см, '
        'цель дефицита ${profile.targetDeficitKcal} ккал, '
        'белок ${profile.proteinGPerKg.toStringAsFixed(1)} г/кг, '
        'коэффициент активности ${profile.activityFactor.toStringAsFixed(2)}.',
      );
    }

    if (measurement != null) {
      buffer.writeln(
        'Тело (${measurement.day}): вес ${measurement.weightKg.toStringAsFixed(1)} кг'
        '${measurement.bodyFatPct == null ? '' : ', жир ${measurement.bodyFatPct!.toStringAsFixed(1)}%'}'
        '${measurement.muscleMassKg == null ? '' : ', мышцы ${measurement.muscleMassKg!.toStringAsFixed(1)} кг'}'
        '${measurement.bmrKcal == null ? '' : ', BMR ${measurement.bmrKcal!.round()} ккал'}.',
      );
    } else {
      buffer.writeln('Тело: замеров пока нет.');
    }

    if (healthDays.isEmpty && lastSleep == null) {
      buffer.writeln('Сон: данных Health Connect нет.');
    } else {
      final night =
          lastSleep != null &&
              lastSleep.sleepMinutes != null &&
              lastSleep.day.compareTo(shiftDay(key, -2)) >= 0
          ? lastSleep
          : null;
      if (night != null) {
        final bed = night.sleepStart == null
            ? ''
            : ', отбой ${_clock(night.sleepStart!)}';
        final wake = night.sleepEnd == null
            ? ''
            : ', подъём ${_clock(night.sleepEnd!)}';
        buffer.writeln(
          'Сон прошлой ночью (${night.day}): ${_duration(night.sleepMinutes!)}$bed$wake. '
          'Это актуальные данные: используй их и не спрашивай, сколько пользователь спал.',
        );
      } else {
        buffer.writeln('Сон прошлой ночью: данных нет.');
      }
      buffer.writeln('Сон и активность за 7 дней:');
      for (final health in healthDays.take(7)) {
        final sleep = health.sleepMinutes == null
            ? 'нет данных'
            : _duration(health.sleepMinutes!);
        final bed = health.sleepStart == null
            ? ''
            : ', отбой ${_clock(health.sleepStart!)}';
        final wake = health.sleepEnd == null
            ? ''
            : ', подъём ${_clock(health.sleepEnd!)}';
        buffer.writeln(
          '  ${health.day}: $sleep$bed$wake, '
          'шаги ${health.steps}, активные ${health.activeKcal.round()} ккал.',
        );
      }
    }

    final programs = await _db.workoutPlans.programNames();
    final workoutWeek = await _db.workoutPlans.week();
    final weekday = dayStart(key).weekday;
    final programByWeekday = {
      for (final value in workoutWeek) value.weekday: value.programDay,
    };
    final todayProgram = programByWeekday[weekday];
    buffer.writeln(
      'Программы: ${programs.entries.map((entry) => '${entry.key} — ${entry.value}').join(', ')}.',
    );
    buffer.writeln(
      'Шаблон недели: ${[for (var wd = 1; wd <= 7; wd++) '${WorkoutWeekDay.shortLabels[wd - 1]} — '
            '${programByWeekday[wd] == null ? 'отдых' : programs[programByWeekday[wd]] ?? 'программа ${programByWeekday[wd]}'}'].join('; ')}.',
    );
    buffer.writeln(
      'Сегодня (${WorkoutWeekDay.shortLabels[weekday - 1]}): '
      '${todayProgram == null ? 'отдых' : programs[todayProgram] ?? 'программа $todayProgram'}.',
    );

    if (settings.calendarEnabled && settings.useCalendarShifts) {
      buffer.writeln('График смен: из календаря (см. календарь ниже).');
    } else if (schedule.isEmpty) {
      buffer.writeln('График смен: не загружен.');
    } else {
      final today = schedule.where((value) => value.date == key).firstOrNull;
      buffer.writeln(
        'График смен: ${today == null ? 'сегодня без отметки' : 'сегодня ${today.type.label.toLowerCase()}'}. '
        'Диапазон −7…+7: '
        '${schedule.map((value) => '${value.date} ${value.type.label.toLowerCase()}').join('; ')}.',
      );
    }

    if (settings.calendarEnabled) {
      if (calendarEvents.isEmpty) {
        buffer.writeln('Календарь: за 7 дней назад и вперёд событий нет.');
      } else {
        buffer.writeln('Календарь (7 дней назад — 7 вперёд):');
        for (var offset = -7; offset <= 7; offset++) {
          final day = shiftDay(key, offset);
          final events = calendarEvents
              .where((event) => dayKey(event.startAt) == day)
              .take(5)
              .map((event) => '${_eventTime(event)} ${event.title}')
              .toList(growable: false);
          if (events.isNotEmpty) {
            buffer.writeln('  $day: ${events.join('; ')}');
          }
        }
      }
    }

    final bmr = _bmr(profile, measurement);
    if (bmr != null) {
      final expenditure = bmr * (profile?.activityFactor ?? 1.375);
      buffer.writeln(
        'Оценка расхода: ${expenditure.round()} ккал/сутки '
        '(BMR ${bmr.round()} × активность).',
      );
      final averageIntake = _averageKcal(weekTotals);
      if (averageIntake != null) {
        buffer.writeln(
          'Средний дефицит за 7 дней: '
          '${(expenditure - averageIntake).round()} ккал/сутки '
          '(среднее потребление ${averageIntake.round()} ккал).',
        );
      }
    }

    buffer.writeln('Питание за предыдущие 6 дней:');
    for (final day in weekTotals) {
      if (day.day == key) continue;
      final t = day.totals;
      buffer.writeln(
        '  ${day.day}: ${t.kcal.round()} ккал, '
        'Б ${t.proteinG.toStringAsFixed(0)} г, '
        'Ж ${t.fatG.toStringAsFixed(0)} г, '
        'У ${t.carbsG.toStringAsFixed(0)} г, '
        '${day.entryCount} записей.',
      );
    }

    buffer.writeln(
      'Питание сегодня: ${totals.totals.kcal.round()} ккал, '
      'Б ${totals.totals.proteinG.toStringAsFixed(0)} г, '
      'Ж ${totals.totals.fatG.toStringAsFixed(0)} г, '
      'У ${totals.totals.carbsG.toStringAsFixed(0)} г '
      '(${totals.entryCount} записей).',
    );

    final entries = await _db.entries.forDay(key);
    if (entries.isNotEmpty) {
      buffer.writeln('Дневник за сегодня:');
      for (final entry in entries.take(24)) {
        final unit = entry.isDrink ? 'мл' : 'г';
        final drink = entry.isDrink
            ? ', ${entry.drinkKind?.label.toLowerCase() ?? 'напиток'}'
            : '';
        buffer.writeln(
          '  ${_clock(entry.consumedAt)} ${entry.mealType.label.toLowerCase()}: '
          '${entry.name} ${entry.grams.round()} $unit, '
          '${entry.facts.kcal.round()} ккал$drink.',
        );
      }
      if (entries.length > 24) {
        buffer.writeln('  … и ещё ${entries.length - 24} записей.');
      }
    }

    final waterMl = await _db.entries.waterMlForDay(key);
    final otherDrinks = <DrinkKind, double>{};
    for (final drink in await _db.entries.drinksForDay(key)) {
      final kind = drink.drinkKind;
      if (kind == null || kind == DrinkKind.water) continue;
      otherDrinks.update(
        kind,
        (value) => value + drink.volumeMl,
        ifAbsent: () => drink.volumeMl,
      );
    }
    buffer.writeln('Вода сегодня: ${waterMl.round()} мл.');
    if (otherDrinks.isNotEmpty) {
      buffer.writeln(
        'Другие напитки: '
        '${otherDrinks.entries.map((entry) => '${entry.key.label.toLowerCase()} ${entry.value.round()} мл').join(', ')}.',
      );
    }

    if (sessions.isEmpty) {
      buffer.writeln('Тренировки: завершённых сессий пока нет.');
    } else {
      buffer.writeln('Тренировки за последние 7 дней:');
      for (final session in sessions) {
        final logs = await _db.workouts.logsForSession(session.id!);
        final parts = <String>[];
        for (final log in logs.where((value) => value.completed).take(8)) {
          final name = exerciseNames[log.exerciseKey] ?? log.exerciseKey;
          final amount = log.holdSeconds != null
              ? '${log.holdSeconds} с'
              : '${log.reps ?? log.targetReps ?? 0} повт.';
          parts.add('$name ($amount)');
        }
        final duration = session.durationSec == null
            ? 'без времени'
            : '${session.durationSec! ~/ 60} мин';
        buffer.writeln(
          '  ${session.day}: ${programs[session.programDay] ?? 'программа ${session.programDay}'}, '
          '${session.isFinished ? 'выполнена' : 'не завершена'}, $duration'
          '${parts.isEmpty ? '' : ': ${parts.join(', ')}'}.',
        );
      }
    }

    return buffer.toString();
  }

  String _duration(int minutes) {
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    return hours == 0 ? '$rest мин' : '$hours ч $rest мин';
  }

  String _clock(DateTime value) =>
      '${value.hour.toString().padLeft(2, '0')}:'
      '${value.minute.toString().padLeft(2, '0')}';

  String _eventTime(CalendarEvent event) {
    if (event.allDay) return 'весь день';
    return '${_clock(event.startAt)}–${_clock(event.endAt)}';
  }

  double? _bmr(UserProfile? profile, Measurement? measurement) {
    final weight = measurement?.weightKg;
    if (weight == null) return null;
    return EnergyCalculator.resolveBmr(
      sex: profile?.sex ?? Sex.male,
      weightKg: weight,
      heightCm: profile?.heightCm,
      age: profile?.ageAt(DateTime.now()),
      bodyFatPct: measurement?.bodyFatPct,
      manualBmrKcal: measurement?.bmrKcal ?? profile?.manualBmrKcal,
    );
  }

  double? _averageKcal(List<DailyNutritionTotals> days) {
    var sum = 0.0;
    var count = 0;
    for (final day in days) {
      if (day.totals.kcal <= 0) continue;
      sum += day.totals.kcal;
      count++;
    }
    if (count == 0) return null;
    return sum / count;
  }
}
