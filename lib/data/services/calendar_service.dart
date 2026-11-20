import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/calendar_event.dart';

class CalendarException implements Exception {
  const CalendarException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Мост к Android Calendar Provider.
///
/// Никакого OAuth: события читаются из системного календаря, доступного
/// приложению после разрешения пользователя.
class CalendarService {
  CalendarService({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('nefitness/calendar');

  final MethodChannel _channel;

  Future<bool> hasPermissions() async {
    try {
      return await _channel.invokeMethod<bool>('hasPermissions') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Запрашивает доступ на чтение и запись. Возвращает true, если оба выданы.
  Future<bool> ensurePermissions() async {
    if (await hasPermissions()) return true;
    var status = await Permission.calendarFullAccess.status;
    if (!status.isGranted) {
      status = await Permission.calendarFullAccess.request();
    }
    if (status.isGranted) return true;
    // На некоторых прошивках полный доступ выдаётся только через старое
    // разрешение календаря.
    if (status.isPermanentlyDenied) return false;
    return hasPermissions();
  }

  Future<List<CalendarSource>> listCalendars() async {
    try {
      final raw = await _channel.invokeListMethod<Object?>('listCalendars');
      if (raw == null) return const [];
      return raw
          .whereType<Map>()
          .map(
            (value) =>
                CalendarSource.fromNative(value.cast<Object?, Object?>()),
          )
          .toList(growable: false);
    } on PlatformException catch (error) {
      throw CalendarException(
        error.message ?? 'Не удалось прочитать календари',
      );
    } on MissingPluginException {
      throw const CalendarException('Календарь доступен только на Android');
    }
  }

  Future<List<CalendarEvent>> readEvents({
    required DateTime from,
    required DateTime to,
  }) async {
    try {
      final raw = await _channel.invokeListMethod<Object?>('readEvents', {
        'from': from.millisecondsSinceEpoch,
        'to': to.millisecondsSinceEpoch,
      });
      if (raw == null) return const [];
      final syncedAt = DateTime.now();
      return raw
          .whereType<Map>()
          .map(
            (value) => CalendarEvent.fromNative(
              value.cast<Object?, Object?>(),
              syncedAt: syncedAt,
            ),
          )
          .where((event) => event.eventId.isNotEmpty)
          .toList(growable: false);
    } on PlatformException catch (error) {
      throw CalendarException(error.message ?? 'Не удалось прочитать события');
    } on MissingPluginException {
      throw const CalendarException('Календарь доступен только на Android');
    }
  }

  Future<String> insertEvent({
    required String calendarId,
    required String title,
    required DateTime start,
    required DateTime end,
    String? description,
    String? location,
    int reminderMinutes = 0,
    String? timezone,
  }) async {
    try {
      final eventId = await _channel.invokeMethod<String>('insertEvent', {
        'calendarId': calendarId,
        'title': title,
        'begin': start.millisecondsSinceEpoch,
        'end': end.millisecondsSinceEpoch,
        'description': description,
        'location': location,
        'reminderMinutes': reminderMinutes,
        'timezone': timezone ?? start.timeZoneName,
      });
      if (eventId == null || eventId.isEmpty) {
        throw const CalendarException('Календарь не вернул id события');
      }
      return eventId;
    } on PlatformException catch (error) {
      throw CalendarException(error.message ?? 'Не удалось создать событие');
    } on MissingPluginException {
      throw const CalendarException('Календарь доступен только на Android');
    }
  }

  Future<bool> deleteEvent(String eventId) async {
    try {
      return await _channel.invokeMethod<bool>('deleteEvent', {
            'eventId': eventId,
          }) ??
          false;
    } on PlatformException catch (error) {
      throw CalendarException(error.message ?? 'Не удалось удалить событие');
    }
  }
}
