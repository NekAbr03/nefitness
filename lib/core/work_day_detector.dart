import '../data/models/calendar_event.dart';
import '../data/models/enums.dart';

/// Определяет тип рабочего дня по событиям Android-календаря.
///
/// В календаре смены обычно называются «Смена», «Работа», «Shift»,
/// а выходные — «Выходной», «Отпуск», «Day off». Если на день есть
/// явный выходной/отпуск, он важнее смены. Если ничего не подошло —
/// возвращаем null, чтобы UI не показывал ложный бейдж.
WorkDayType? detectCalendarWorkDay(Iterable<CalendarEvent> events) {
  var shift = false;
  var off = false;

  for (final event in events) {
    final title = event.title.toLowerCase().trim();
    // Событие, которое создаёт само приложение, не должно выглядеть сменой
    // даже если в названии программы есть слово Work/Workout.
    if (title.startsWith('тренировка:')) continue;
    if (_offKeywords.any(title.contains)) {
      off = true;
    }
    if (_shiftKeywords.any(title.contains) || _englishShift.hasMatch(title)) {
      shift = true;
    }
  }

  if (off) return WorkDayType.dayOff;
  if (shift) return WorkDayType.shift;
  return null;
}

const List<String> _offKeywords = [
  'выходн',
  'отдых',
  'отпуск',
  'vacation',
  'day off',
  'holiday',
];

const List<String> _shiftKeywords = ['смен', 'работ', 'shift'];

/// Английские слова с границами: `work` не должен совпадать с `workout`,
/// `network` или `homework`.
final RegExp _englishShift = RegExp(
  r'\b(work|working)\b',
  caseSensitive: false,
);
