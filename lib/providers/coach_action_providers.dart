import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/day_key.dart';
import '../data/models/coach_action.dart';
import '../data/models/enums.dart';
import '../data/models/measurement.dart';
import '../data/models/user_profile.dart';
import '../data/models/parsed_workout_plan.dart';
import 'app_providers.dart';
import 'chat_providers.dart';
import 'settings_providers.dart';
import 'dashboard_providers.dart';
import 'memory_providers.dart';
import 'calendar_providers.dart';
import 'workout_providers.dart';

/// Применение действий, которые предложил тренер в чате.
final coachActionsProvider = Provider<CoachActions>(CoachActions.new);

class CoachActions {
  CoachActions(this._ref);

  final Ref _ref;

  Future<String> apply(CoachAction action, {int? messageId}) async {
    final description = await _apply(action);
    if (messageId != null) {
      await _ref.read(chatControllerProvider.notifier).markApplied(messageId);
    }
    return description;
  }

  Future<String> _apply(CoachAction action) async {
    switch (action.type) {
      case 'set_weight':
        return _setWeight(action);
      case 'update_week':
        return _updateWeek(action);
      case 'update_program':
        return _updateProgram(action);
      case 'update_today':
        return _updateToday(action);
      case 'set_workout_note':
        return _setWorkoutNote(action);
      case 'update_profile':
        return _updateProfile(action);
      case 'save_memory':
        return _saveMemory(action);
      case 'add_calendar_event':
        return _addCalendarEvent(action);
      default:
        throw StateError('Неизвестное действие: ${action.type}');
    }
  }

  Future<String> _setWeight(CoachAction action) async {
    final weight = _toDouble(action.data['weight_kg']);
    if (weight == null || weight < 20 || weight > 350) {
      throw StateError('Некорректный вес в действии тренера');
    }
    final fat = _toDouble(action.data['body_fat_pct']);
    final database = _ref.read(appDatabaseProvider);
    await database.measurements.insert(
      Measurement.at(
        measuredAt: DateTime.now(),
        weightKg: weight,
        bodyFatPct: fat != null && fat > 0 && fat < 70 ? fat : null,
        source: MeasurementSource.coach,
      ),
    );
    _ref.invalidate(dashboardProvider);
    _ref.invalidate(measurementsProvider);
    return 'Вес ${weight.toStringAsFixed(1)} кг записан';
  }

  Future<String> _updateWeek(CoachAction action) async {
    final rawDays = action.data['days'];
    if (rawDays is! Map) throw StateError('В действии нет дней недели');

    final days = <int, int?>{};
    for (var weekday = 1; weekday <= 7; weekday++) {
      final value = rawDays['$weekday'] ?? rawDays[weekday];
      final parsed = _toInt(value);
      days[weekday] = (parsed == 1 || parsed == 2) ? parsed : null;
    }
    if (days.values.whereType<int>().isEmpty) {
      throw StateError('Тренер не назначил тренировки');
    }

    await _ref
        .read(workoutActionsProvider)
        .applyWeekSplit(
          ParsedWeekSplit(days: days, note: action.data['note']?.toString()),
        );
    return 'Расписание недели обновлено';
  }

  Future<String> _updateProgram(CoachAction action) async {
    final parsedProgram = _toInt(action.data['program']);
    final program = parsedProgram == 2 ? 2 : 1;
    final items = _parseItems(action.data['items']);
    if (items.isEmpty) throw StateError('В плане нет упражнений');

    await _ref
        .read(workoutActionsProvider)
        .replaceWithParsed(program, ParsedWorkoutPlan(items: items));
    return 'Программа обновлена (${items.length} упр.)';
  }

  Future<String> _updateToday(CoachAction action) async {
    final program = _toInt(action.data['program']) ?? 1;
    final items = _parseItems(action.data['items']);
    if (items.isEmpty) throw StateError('В корректировке нет упражнений');

    final date = action.data['date']?.toString();
    final day = date == null || date.isEmpty ? todayKey() : date;

    await _ref
        .read(appDatabaseProvider)
        .workoutPlans
        .saveOverride(day, program, items);
    _ref.invalidate(selectedOverrideProvider);
    _ref.invalidate(selectedWorkoutProvider);
    return 'Тренировка на сегодня скорректирована';
  }

  List<ParsedExercise> _parseItems(Object? value) {
    if (value is! List) return const [];
    final items = <ParsedExercise>[];
    for (final raw in value) {
      if (raw is Map<String, dynamic>) {
        items.add(ParsedExercise.fromJson(raw));
      } else if (raw is Map) {
        items.add(ParsedExercise.fromJson(raw.cast<String, dynamic>()));
      }
    }
    return items;
  }

  double? _toDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.replaceAll(',', '.'));
    return null;
  }

  int? _toInt(Object? value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  Future<String> _setWorkoutNote(CoachAction action) async {
    final text = action.data['text']?.toString().trim();
    if (text == null || text.isEmpty) {
      throw StateError('Пустая рекомендация тренера');
    }
    final date = action.data['date']?.toString();
    final day = date == null || date.isEmpty ? todayKey() : date;

    await _ref.read(appDatabaseProvider).workoutPlans.saveCoachNote(day, text);
    _ref.invalidate(selectedCoachNoteProvider);
    return 'Рекомендация добавлена к тренировке';
  }

  Future<String> _updateProfile(CoachAction action) async {
    final database = _ref.read(appDatabaseProvider);
    final profile = await database.profile.ensure(UserProfile.initial);
    final settings = await database.settings.getOrCreate();
    final changed = <String>[];

    var nextProfile = profile;
    final deficit = _toInt(action.data['target_deficit_kcal']);
    if (deficit != null && deficit >= 0 && deficit <= 1500) {
      nextProfile = nextProfile.copyWith(targetDeficitKcal: deficit);
      changed.add('дефицит $deficit ккал');
    }

    final protein = _toDouble(action.data['protein_g_per_kg']);
    if (protein != null && protein >= 0.8 && protein <= 3.5) {
      nextProfile = nextProfile.copyWith(proteinGPerKg: protein);
      changed.add('белок ${protein.toStringAsFixed(1)} г/кг');
    }

    final activity = _toDouble(action.data['activity_factor']);
    if (activity != null && activity >= 1.0 && activity <= 2.2) {
      nextProfile = nextProfile.copyWith(activityFactor: activity);
      changed.add('активность ${activity.toStringAsFixed(2)}');
    }

    final height = _toDouble(action.data['height_cm']);
    if (height != null && height >= 100 && height <= 250) {
      nextProfile = nextProfile.copyWith(heightCm: height);
      changed.add('рост ${height.round()} см');
    }

    final birthYear = _toInt(action.data['birth_year']);
    if (birthYear != null &&
        birthYear >= 1900 &&
        birthYear <= DateTime.now().year - 10) {
      nextProfile = nextProfile.copyWith(birthYear: birthYear);
      changed.add('год рождения $birthYear');
    }

    if (changed.isNotEmpty) {
      await database.profile.save(
        nextProfile.copyWith(updatedAt: DateTime.now()),
      );
    }

    var nextSettings = settings;
    final workStart = _toInt(action.data['work_start_hour']);
    final workEnd = _toInt(action.data['work_end_hour']);
    if (workStart != null &&
        workEnd != null &&
        workStart >= 0 &&
        workStart < workEnd &&
        workEnd <= 24) {
      nextSettings = nextSettings.copyWith(
        workStartHour: workStart,
        workEndHour: workEnd,
      );
      changed.add('работа $workStart:00–$workEnd:00');
    }

    final patternRaw = action.data['work_pattern']?.toString();
    if (patternRaw != null && patternRaw.isNotEmpty) {
      final pattern = WorkPattern.fromCode(patternRaw);
      nextSettings = nextSettings.copyWith(workPattern: pattern);
      changed.add('формат ${pattern.label.toLowerCase()}');
    }

    if (!identical(nextSettings, settings)) {
      await database.settings.save(
        nextSettings.copyWith(updatedAt: DateTime.now()),
      );
    }

    if (changed.isEmpty) {
      throw StateError('В действии нет корректных полей профиля');
    }

    _ref.invalidate(dashboardProvider);
    _ref.invalidate(profileControllerProvider);
    _ref.invalidate(settingsControllerProvider);
    return 'Обновлено: ${changed.join(', ')}';
  }

  Future<String> _saveMemory(CoachAction action) async {
    final key = action.data['key']?.toString().trim() ?? '';
    final value = action.data['value']?.toString().trim() ?? '';
    if (key.isEmpty || value.isEmpty) {
      throw StateError('В действии памяти нет key или value');
    }
    final memory = await _ref
        .read(appDatabaseProvider)
        .memories
        .save(
          key: key,
          category: action.data['category']?.toString() ?? 'other',
          value: value,
          source: 'coach',
        );
    _ref.invalidate(coachMemoryProvider);
    _ref.invalidate(databaseStatsProvider);
    return 'Запомнено: ${memory.title}';
  }

  Future<String> _addCalendarEvent(CoachAction action) async {
    final rawDate = action.data['date']?.toString().trim();
    final date = DateTime.tryParse(
      rawDate == null || rawDate.isEmpty ? todayKey() : rawDate,
    );
    if (date == null) {
      throw StateError('Некорректная дата события');
    }
    final rawTime = action.data['start_time']?.toString().trim() ?? '19:00';
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(rawTime);
    if (match == null) {
      throw StateError('Время события должно быть в формате ЧЧ:ММ');
    }
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    if (hour > 23 || minute > 59) {
      throw StateError('Некорректное время события');
    }
    final start = DateTime(date.year, date.month, date.day, hour, minute);
    if (!start.isAfter(DateTime.now())) {
      throw StateError('Нельзя создать событие в прошлом');
    }
    final duration = _toInt(action.data['duration_minutes']) ?? 45;
    final title = action.data['title']?.toString().trim();
    final description = action.data['description']?.toString().trim();
    final reminder = _toInt(action.data['reminder_minutes']);

    final eventId = await _ref
        .read(calendarActionsProvider)
        .addEvent(
          start: start,
          durationMinutes: duration,
          title: title == null || title.isEmpty ? 'Тренировка' : title,
          description: description == null || description.isEmpty
              ? null
              : description,
          reminderMinutes: reminder,
        );
    _ref.invalidate(calendarEventsProvider);
    return 'Событие добавлено в календарь ($eventId)';
  }
}
