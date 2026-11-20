import 'dart:io';

import 'package:home_widget/home_widget.dart';

import '../../core/day_key.dart';
import '../db/app_database.dart';
import '../models/user_profile.dart';
import 'dashboard_service.dart';

/// Обновляет домашний виджет: калории, шаги, вода и тренировка на сегодня.
///
/// Виджет не должен ломать приложение, поэтому любые ошибки платформы
/// (нет виджета, нет плагина, тестовая среда) глушатся.
class WidgetService {
  WidgetService(this._db);

  static const String androidProvider = 'NeFitnessWidgetProvider';

  final AppDatabase _db;

  Future<void> update() async {
    if (!Platform.isAndroid) return;
    try {
      final now = DateTime.now();
      final day = dayKey(now);
      final profile = await _db.profile.ensure(UserProfile.initial);
      final data = await DashboardService(
        _db,
      ).loadDay(day: day, profile: profile, now: now);
      final waterMl = await _db.entries.waterMlForDay(day);
      final week = await _db.workoutPlans.week();
      final override = await _db.workoutPlans.overrideFor(day);
      final programs = await _db.workoutPlans.programNames();

      var programDay = override?.programId;
      if (override == null) {
        for (final item in week) {
          if (item.weekday == now.weekday) {
            programDay = item.programDay;
            break;
          }
        }
      }
      final workout = override != null
          ? (programs[override.programId] ?? 'Корректировка тренера')
          : programDay == null
          ? 'Отдых'
          : (programs[programDay] ?? 'Программа $programDay');

      final eaten = data.eatenKcal.round();
      final target = data.calorieTarget;
      final percent = target == null || target <= 0
          ? 0
          : ((eaten / target) * 100).round().clamp(0, 100);

      await HomeWidget.saveWidgetData<String>(
        'nefitness_kcal',
        target == null ? '$eaten ккал' : '$eaten / $target ккал',
      );
      await HomeWidget.saveWidgetData<int>('nefitness_kcal_percent', percent);
      await HomeWidget.saveWidgetData<String>(
        'nefitness_stats',
        'Шаги ${_steps(data.health?.steps ?? 0)} · Вода ${_liters(waterMl)}',
      );
      await HomeWidget.saveWidgetData<String>(
        'nefitness_workout',
        'Тренировка: $workout',
      );
      await HomeWidget.updateWidget(androidName: androidProvider);
    } catch (_) {
      // Виджет — необязательная функция; ошибка обновления не критична.
    }
  }

  /// Просит лаунчер закрепить виджет на главном экране.
  Future<bool> requestPin() async {
    if (!Platform.isAndroid) return false;
    try {
      final supported = await HomeWidget.isRequestPinWidgetSupported();
      if (supported != true) return false;
      await HomeWidget.requestPinWidget(androidName: androidProvider);
      return true;
    } catch (_) {
      return false;
    }
  }

  static String _steps(int value) {
    final digits = value.abs().toString();
    final buffer = StringBuffer();
    for (var index = 0; index < digits.length; index++) {
      if (index > 0 && (digits.length - index) % 3 == 0) buffer.write(' ');
      buffer.write(digits[index]);
    }
    return buffer.toString();
  }

  static String _liters(double ml) {
    final liters = ml / 1000;
    var text = liters.toStringAsFixed(liters >= 10 ? 0 : 2);
    if (text.contains('.')) {
      text = text.replaceFirst(RegExp(r'\.?0+$'), '');
    }
    return '${text.replaceAll('.', ',')} л';
  }
}
