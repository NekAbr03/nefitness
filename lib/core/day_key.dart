/// Ключ дня вида `2026-11-18` в локальном часовом поясе устройства.
///
/// Все агрегаты в БД (приёмы пищи, шаги, тренировки) группируются по такому
/// ключу, поэтому он не зависит от времени суток и часового пояса при чтении.
String dayKey(DateTime value) {
  final local = value.toLocal();
  final year = local.year.toString().padLeft(4, '0');
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

/// Начало суток (00:00 локального времени) для ключа дня.
DateTime dayStart(String key) {
  final parts = key.split('-');
  if (parts.length != 3) {
    throw ArgumentError.value(key, 'key', 'Ожидался формат yyyy-MM-dd');
  }
  return DateTime(
    int.parse(parts[0]),
    int.parse(parts[1]),
    int.parse(parts[2]),
  );
}

/// Следующие сутки после ключа дня (полночь локального времени).
DateTime dayEnd(String key) => dayStart(shiftDay(key, 1));

/// Сдвиг ключа дня на [days] суток (может быть отрицательным).
String shiftDay(String key, int days) {
  final start = dayStart(key);
  return dayKey(DateTime(start.year, start.month, start.day + days));
}

/// Количество суток между двумя ключами (положительное, если [to] позже [from]).
int daysBetween(String from, String to) {
  final a = dayStart(from);
  final b = dayStart(to);
  return DateTime(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime(a.year, a.month, a.day)).inDays;
}

/// Сегодняшний ключ дня.
String todayKey([DateTime? now]) => dayKey(now ?? DateTime.now());
