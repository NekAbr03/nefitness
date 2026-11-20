import 'package:flutter/foundation.dart';

import 'map_codec.dart';

/// Календарь, доступный через Android Calendar Provider.
@immutable
class CalendarSource {
  const CalendarSource({
    required this.id,
    required this.name,
    this.accountName = '',
    this.accountType = '',
    this.color = 0,
    this.isPrimary = false,
    this.accessLevel = 0,
  });

  final String id;
  final String name;
  final String accountName;
  final String accountType;
  final int color;
  final bool isPrimary;

  /// 0 — нет доступа, 100 — занятость, 200 — чтение, 300 — ответы,
  /// 400 — запись, 500 — соавтор, 600 — владелец, 700 — root.
  final int accessLevel;

  bool get isWritable => accessLevel >= 400;

  String get label {
    final account = accountName.trim();
    if (account.isEmpty || account == name) return name;
    return '$name · $account';
  }

  factory CalendarSource.fromNative(Map<Object?, Object?> map) {
    return CalendarSource(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? 'Календарь',
      accountName: map['account']?.toString() ?? '',
      accountType: map['accountType']?.toString() ?? '',
      color: (map['color'] as num?)?.toInt() ?? 0,
      isPrimary: map['primary'] == true,
      accessLevel: (map['accessLevel'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CalendarSource &&
          other.id == id &&
          other.name == name &&
          other.accountName == accountName &&
          other.color == color &&
          other.isPrimary == isPrimary &&
          other.accessLevel == accessLevel;

  @override
  int get hashCode =>
      Object.hash(id, name, accountName, color, isPrimary, accessLevel);
}

/// Событие календаря в локальном кэше.
///
/// Кэш перезаписывается при каждой синхронизации, поэтому coach-контекст
/// читает события из SQLite и не зависит от сети.
@immutable
class CalendarEvent {
  const CalendarEvent({
    this.id,
    required this.eventId,
    required this.calendarId,
    this.calendarName = '',
    required this.title,
    required this.startAt,
    required this.endAt,
    this.allDay = false,
    this.location,
    this.description,
    this.availability = 'busy',
    required this.syncedAt,
  });

  final int? id;
  final String eventId;
  final String calendarId;
  final String calendarName;
  final String title;
  final DateTime startAt;
  final DateTime endAt;
  final bool allDay;
  final String? location;
  final String? description;

  /// busy / free / tentative.
  final String availability;
  final DateTime syncedAt;

  bool get isBusy => availability != 'free';

  Duration get duration => endAt.difference(startAt);

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'event_id': eventId,
    'calendar_id': calendarId,
    'calendar_name': calendarName,
    'title': title,
    'start_at': dateToMs(startAt),
    'end_at': dateToMs(endAt),
    'all_day': boolToInt(allDay),
    'location': location,
    'description': description,
    'availability': availability,
    'synced_at': dateToMs(syncedAt),
  };

  factory CalendarEvent.fromMap(Map<String, Object?> map) {
    return CalendarEvent(
      id: intOrNull(map['id']),
      eventId: stringOrNull(map['event_id']) ?? '',
      calendarId: stringOrNull(map['calendar_id']) ?? '',
      calendarName: stringOrNull(map['calendar_name']) ?? '',
      title: stringOrNull(map['title']) ?? 'Без названия',
      startAt: dateFrom(map['start_at']),
      endAt: dateFrom(map['end_at']),
      allDay: boolFrom(map['all_day']),
      location: stringOrNull(map['location']),
      description: stringOrNull(map['description']),
      availability: stringOrNull(map['availability']) ?? 'busy',
      syncedAt: dateFrom(map['synced_at']),
    );
  }

  /// Разбор ответа MethodChannel из Android.
  factory CalendarEvent.fromNative(
    Map<Object?, Object?> map, {
    required DateTime syncedAt,
  }) {
    return CalendarEvent(
      eventId: map['eventId']?.toString() ?? '',
      calendarId: map['calendarId']?.toString() ?? '',
      calendarName: map['calendarName']?.toString() ?? '',
      title: map['title']?.toString() ?? 'Без названия',
      startAt: DateTime.fromMillisecondsSinceEpoch(
        (map['begin'] as num?)?.toInt() ?? 0,
      ),
      endAt: DateTime.fromMillisecondsSinceEpoch(
        (map['end'] as num?)?.toInt() ?? 0,
      ),
      allDay: map['allDay'] == true,
      location: map['location']?.toString(),
      description: map['description']?.toString(),
      availability: map['availability']?.toString() ?? 'busy',
      syncedAt: syncedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CalendarEvent &&
          other.id == id &&
          other.eventId == eventId &&
          other.calendarId == calendarId &&
          other.title == title &&
          other.startAt == startAt &&
          other.endAt == endAt &&
          other.allDay == allDay &&
          other.availability == availability;

  @override
  int get hashCode => Object.hash(
    id,
    eventId,
    calendarId,
    title,
    startAt,
    endAt,
    allDay,
    availability,
  );
}
