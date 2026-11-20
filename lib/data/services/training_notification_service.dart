import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Локальные уведомления о тренировках.
///
/// Дублируют напоминание из календаря: даже если календарь не синхронизируется
/// или событие создано без аккаунта Google, телефон напомнит о тренировке.
class TrainingNotifications {
  TrainingNotifications._();

  static final TrainingNotifications instance = TrainingNotifications._();

  static const String _channelId = 'training_reminders';
  static const String _channelName = 'Тренировки';
  static const String _channelDescription =
      'Напоминания о запланированных тренировках neFitness';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;
    tz_data.initializeTimeZones();
    try {
      final timezone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(timezone.identifier));
    } catch (_) {
      // Оставляем UTC/локальную зону, которую timezone выбрал по умолчанию.
    }
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _plugin.initialize(settings: settings);
    _initialized = true;
  }

  Future<bool> ensurePermissions() async {
    await initialize();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return false;
    final granted = await android.requestNotificationsPermission();
    return granted ?? true;
  }

  /// Ставит уведомление за [minutesBefore] минут до старта.
  ///
  /// Возвращает false, если тренировка уже прошла или разрешение не выдано.
  Future<bool> scheduleTraining({
    required String key,
    required DateTime start,
    required String title,
    required String body,
    required int minutesBefore,
  }) async {
    final now = DateTime.now();
    if (!start.isAfter(now)) return false;
    if (!await ensurePermissions()) return false;

    final target = start.subtract(
      Duration(minutes: minutesBefore.clamp(0, 240).toInt()),
    );
    final scheduled = target.isAfter(now)
        ? target
        : now.add(const Duration(seconds: 5));

    await _plugin.zonedSchedule(
      id: _stableId(key),
      scheduledDate: tz.TZDateTime.from(scheduled, tz.local),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      title: title,
      body: body,
      payload: key,
    );
    return true;
  }

  Future<void> cancel(String key) async {
    await initialize();
    await _plugin.cancel(id: _stableId(key));
  }

  Future<void> cancelAll() async {
    await initialize();
    await _plugin.cancelAll();
  }

  int _stableId(String key) {
    var hash = 0;
    for (final unit in key.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return hash;
  }
}
