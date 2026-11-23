import 'package:flutter_test/flutter_test.dart';
import 'package:ne_fitness/core/work_day_detector.dart';
import 'package:ne_fitness/data/models/calendar_event.dart';
import 'package:ne_fitness/data/models/enums.dart';

CalendarEvent _event(String title) {
  final now = DateTime(2026, 11, 24, 9);
  return CalendarEvent(
    eventId: title,
    calendarId: 'test',
    title: title,
    startAt: now,
    endAt: now.add(const Duration(hours: 8)),
    syncedAt: now,
  );
}

void main() {
  test('пустой календарь не даёт типа дня', () {
    expect(detectCalendarWorkDay(const []), isNull);
  });

  test('смена и работа распознаются как смена', () {
    expect(detectCalendarWorkDay([_event('Смена')]), WorkDayType.shift);
    expect(
      detectCalendarWorkDay([_event('Работа 08:00–20:00')]),
      WorkDayType.shift,
    );
    expect(detectCalendarWorkDay([_event('Night shift')]), WorkDayType.shift);
  });

  test('выходной и отпуск важнее смены', () {
    expect(detectCalendarWorkDay([_event('Выходной')]), WorkDayType.dayOff);
    expect(detectCalendarWorkDay([_event('Отпуск')]), WorkDayType.dayOff);
    expect(
      detectCalendarWorkDay([_event('Смена'), _event('Отпуск')]),
      WorkDayType.dayOff,
    );
  });

  test('обычное событие не считается работой', () {
    expect(detectCalendarWorkDay([_event('День рождения')]), isNull);
    expect(detectCalendarWorkDay([_event('Врач')]), isNull);
  });

  test('work не срабатывает на workout/network и на событие тренировки', () {
    expect(detectCalendarWorkDay([_event('Workout A')]), isNull);
    expect(detectCalendarWorkDay([_event('Network call')]), isNull);
    expect(detectCalendarWorkDay([_event('Тренировка: Work')]), isNull);
    expect(detectCalendarWorkDay([_event('Work')]), WorkDayType.shift);
  });
}
