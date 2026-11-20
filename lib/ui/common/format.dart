import 'package:intl/intl.dart';

final DateFormat _dayFormat = DateFormat('EEEE, d MMMM', 'ru');
final DateFormat _clockFormat = DateFormat('HH:mm', 'ru');
final DateFormat _shortDayFormat = DateFormat('d MMM', 'ru');
final DateFormat _weekdayFormat = DateFormat('EEE', 'ru');

/// «Среда, 19 ноября» с заглавной буквы.
String formatDayTitle(DateTime date) {
  final value = _dayFormat.format(date);
  if (value.isEmpty) return value;
  return value[0].toUpperCase() + value.substring(1);
}

String formatShortDay(DateTime date) => _shortDayFormat.format(date);

String formatWeekdayShort(DateTime date) => _weekdayFormat.format(date);

String formatClock(DateTime date) => _clockFormat.format(date);

String formatKcal(double value) => value.round().toString();

String formatGrams(double value) {
  if ((value - value.roundToDouble()).abs() < 0.05) {
    return value.round().toString();
  }
  return value.toStringAsFixed(1);
}

String formatWeight(double value) => value.toStringAsFixed(1);

/// 250 → «250 мл», 1250 → «1,25 л».
String formatMl(double value) => '${value.round()} мл';

String formatLiters(double ml) {
  final liters = ml / 1000;
  var text = liters.toStringAsFixed(liters >= 10 ? 0 : 2);
  if (text.contains('.')) {
    text = text.replaceFirst(RegExp(r'\.?0+$'), '');
  }
  return '${text.replaceAll('.', ',')} л';
}

/// 9120 → «9 120».
String formatSteps(int value) {
  final digits = value.abs().toString();
  final buffer = StringBuffer();
  for (var index = 0; index < digits.length; index++) {
    if (index > 0 && (digits.length - index) % 3 == 0) buffer.write(' ');
    buffer.write(digits[index]);
  }
  return value < 0 ? '−$buffer' : buffer.toString();
}

String formatSleep(int? minutes) {
  if (minutes == null || minutes <= 0) return '—';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  if (hours == 0) return '$rest мин';
  return '$hours ч $rest мин';
}

/// «−320 ккал» / «+120 ккал» с настоящим минусом.
String formatSignedKcal(double value) {
  final rounded = value.round();
  if (rounded > 0) return '−$rounded ккал';
  if (rounded < 0) return '+${-rounded} ккал';
  return '0 ккал';
}
