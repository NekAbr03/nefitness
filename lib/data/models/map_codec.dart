/// Приведение значений из SQLite (`int`, `double`, `String`, `null`) к типам
/// модели. SQLite не хранит bool и DateTime, поэтому граница преобразования
/// собрана в одном месте.
int? intOrNull(Object? value) => (value as num?)?.toInt();

/// Мягкое приведение для `copyWith`: позволяет передать `180` там, где ждут
/// `double?`, и не падать на `int` из литерала.
int? asIntOrNull(Object? value) => (value as num?)?.toInt();

/// См. [asIntOrNull].
double? asDoubleOrNull(Object? value) => (value as num?)?.toDouble();

int intOr(Object? value, [int fallback = 0]) =>
    (value as num?)?.toInt() ?? fallback;

double? doubleOrNull(Object? value) => (value as num?)?.toDouble();

double doubleOr(Object? value, [double fallback = 0]) =>
    (value as num?)?.toDouble() ?? fallback;

String? stringOrNull(Object? value) => value as String?;

int boolToInt(bool value) => value ? 1 : 0;

bool boolFrom(Object? value) => value is int ? value != 0 : value == true;

int dateToMs(DateTime value) => value.millisecondsSinceEpoch;

int? dateToMsOrNull(DateTime? value) => value?.millisecondsSinceEpoch;

DateTime dateFrom(Object? value) =>
    DateTime.fromMillisecondsSinceEpoch(intOr(value));

DateTime? dateOrNull(Object? value) =>
    value == null ? null : DateTime.fromMillisecondsSinceEpoch(intOr(value));
