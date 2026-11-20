import 'dart:math' as math;

/// Тип записи сна из Health Connect.
enum SleepKind {
  /// Сессия сна целиком (время в постели, может включать бодрствование).
  session,

  /// Общая фаза «спит» без детализации.
  asleep,

  /// Глубокий сон.
  deep,

  /// Лёгкий сон.
  light,

  /// REM-сон.
  rem,

  /// Неизвестная фаза — считаем сном.
  unknown,

  /// Бодрствование внутри сна или в постели.
  awake,

  /// Время в постели.
  inBed,

  /// Вышел из постели.
  outOfBed,
}

/// Одна запись Health Connect о сне.
class SleepRecord {
  const SleepRecord({
    required this.source,
    required this.kind,
    required this.start,
    required this.end,
  });

  /// Источник записи: Sleep as Android, GadgetBridge, Google Fit и т.п.
  final String source;
  final SleepKind kind;
  final DateTime start;
  final DateTime end;
}

/// Итог за сутки: минуты сна и границы ночи.
class SleepStats {
  const SleepStats({this.minutes, this.start, this.end});

  final int? minutes;
  final DateTime? start;
  final DateTime? end;
}

/// Считает сон, который закончился в выбранный день.
///
/// Health Connect отдаёт и сессию целиком (`SLEEP_SESSION`), и её фазы
/// (`SLEEP_ASLEEP`, `SLEEP_DEEP`, `SLEEP_AWAKE` и т.д.). Сессия — это время
/// в постели: если человек проснулся ночью, она длиннее реального сна.
/// Поэтому сначала суммируем фазы сна, а сессию используем только когда фаз
/// нет — и тогда вычитаем из неё бодрствование.
///
/// Записи разных приложений могут дублировать одну и ту же ночь. Сессии
/// объединяются в clusters, и внутри cluster берётся один источник с
/// наибольшим сном, а не сумма всех источников.
SleepStats aggregateSleep(
  Iterable<SleepRecord> records, {
  required DateTime dayStart,
  required DateTime dayEnd,
}) {
  final windowStart = dayStart.subtract(const Duration(hours: 20));
  final windowEnd = dayEnd.add(const Duration(hours: 6));

  final all = records.where((r) => r.end.isAfter(r.start)).toList();
  if (all.isEmpty) return const SleepStats();

  final sessions = all
      .where(
        (r) =>
            r.kind == SleepKind.session && _endedInDay(r.end, dayStart, dayEnd),
      )
      .map((r) => _Span(r.start, r.end))
      .toList();
  final sessionSpans = _merge(_clipAll(sessions, windowStart, windowEnd));

  List<_Span> clusters;
  if (sessionSpans.isNotEmpty) {
    clusters = sessionSpans;
  } else {
    clusters = _stageOnlyClusters(all, windowStart, dayStart, dayEnd);
    if (clusters.isEmpty) {
      final bed = all
          .where(
            (r) =>
                r.kind == SleepKind.inBed &&
                _endedInDay(r.end, dayStart, dayEnd),
          )
          .map((r) => _Span(r.start, r.end))
          .toList();
      clusters = _merge(_clipAll(bed, windowStart, windowEnd));
    }
  }
  if (clusters.isEmpty) return const SleepStats();

  var totalMs = 0;
  for (final cluster in clusters) {
    totalMs += _clusterSleepMs(all, cluster);
  }

  final minutes = (totalMs / Duration.millisecondsPerMinute).round().clamp(
    0,
    16 * 60,
  );
  if (minutes == 0) return const SleepStats();

  return SleepStats(
    minutes: minutes,
    start: clusters.first.start,
    end: clusters.last.end,
  );
}

/// Сон внутри одного cluster: сначала фазы, потом сессия минус бодрствование.
int _clusterSleepMs(List<SleepRecord> all, _Span cluster) {
  final bySource = <String, List<SleepRecord>>{};
  for (final record in all) {
    if (!_isSleepStage(record.kind)) continue;
    if (!_overlaps(record, cluster)) continue;
    bySource.putIfAbsent(record.source, () => []).add(record);
  }

  var bestStageMs = 0;
  for (final sourceRecords in bySource.values) {
    final detailed = _merge(
      _clipAll(
        sourceRecords
            .where((r) => _isDetailedStage(r.kind))
            .map((r) => _Span(r.start, r.end))
            .toList(),
        cluster.start,
        cluster.end,
      ),
    );
    final generic = _merge(
      _clipAll(
        sourceRecords
            .where((r) => _isGenericStage(r.kind))
            .map((r) => _Span(r.start, r.end))
            .toList(),
        cluster.start,
        cluster.end,
      ),
    );
    // Если приложение пишет и общую фазу, и детальные, не считаем их дважды.
    final extraGeneric = _subtract(generic, detailed);
    final asleep = _merge([...detailed, ...extraGeneric]);
    bestStageMs = math.max(bestStageMs, _totalMs(asleep));
  }
  if (bestStageMs > 0) return bestStageMs;

  final sessions = _merge(
    _clipAll(
      all
          .where((r) => r.kind == SleepKind.session && _overlaps(r, cluster))
          .map((r) => _Span(r.start, r.end))
          .toList(),
      cluster.start,
      cluster.end,
    ),
  );
  final baseMs = sessions.isEmpty ? _totalMs([cluster]) : _totalMs(sessions);
  return math.max(0, baseMs - _maxAwakeMs(all, cluster));
}

/// Максимальное бодрствование одного источника внутри cluster.
///
/// Максимум, а не сумма: несколько приложений могут писать один и тот же
/// период бодрствования.
int _maxAwakeMs(List<SleepRecord> all, _Span cluster) {
  final bySource = <String, List<_Span>>{};
  for (final record in all) {
    if (record.kind != SleepKind.awake && record.kind != SleepKind.outOfBed) {
      continue;
    }
    if (!_overlaps(record, cluster)) continue;
    bySource
        .putIfAbsent(record.source, () => [])
        .add(_Span(record.start, record.end));
  }

  var best = 0;
  for (final spans in bySource.values) {
    best = math.max(
      best,
      _totalMs(_merge(_clipAll(spans, cluster.start, cluster.end))),
    );
  }
  return best;
}

/// Если сессий нет, собираем фазы в clusters по разрывам больше 4 часов.
List<_Span> _stageOnlyClusters(
  List<SleepRecord> all,
  DateTime windowStart,
  DateTime dayStart,
  DateTime dayEnd,
) {
  final stages = all
      .where(
        (r) =>
            _isSleepStage(r.kind) &&
            !r.end.isBefore(windowStart) &&
            !r.end.isAfter(dayEnd),
      )
      .map((r) => _Span(r.start, r.end))
      .toList();
  if (stages.isEmpty) return const [];

  stages.sort((a, b) => a.start.compareTo(b.start));
  final clusters = <_Span>[];
  var start = stages.first.start;
  var end = stages.first.end;
  for (final span in stages.skip(1)) {
    if (span.start.difference(end) > const Duration(hours: 4)) {
      clusters.add(_Span(start, end));
      start = span.start;
      end = span.end;
    } else if (span.end.isAfter(end)) {
      end = span.end;
    }
  }
  clusters.add(_Span(start, end));

  // Вчерашний утренний сон тоже попадает в окно — отбрасываем его.
  return clusters.where((c) => !c.end.isBefore(dayStart)).toList();
}

bool _isSleepStage(SleepKind kind) =>
    kind == SleepKind.asleep ||
    kind == SleepKind.deep ||
    kind == SleepKind.light ||
    kind == SleepKind.rem ||
    kind == SleepKind.unknown;

bool _isDetailedStage(SleepKind kind) =>
    kind == SleepKind.deep || kind == SleepKind.light || kind == SleepKind.rem;

bool _isGenericStage(SleepKind kind) =>
    kind == SleepKind.asleep || kind == SleepKind.unknown;

bool _endedInDay(DateTime end, DateTime dayStart, DateTime dayEnd) =>
    !end.isBefore(dayStart) && !end.isAfter(dayEnd);

bool _overlaps(SleepRecord record, _Span span) =>
    record.end.isAfter(span.start) && record.start.isBefore(span.end);

List<_Span> _clipAll(List<_Span> spans, DateTime start, DateTime end) {
  final out = <_Span>[];
  for (final span in spans) {
    final from = span.start.isBefore(start) ? start : span.start;
    final to = span.end.isAfter(end) ? end : span.end;
    if (to.isAfter(from)) out.add(_Span(from, to));
  }
  return out;
}

List<_Span> _merge(List<_Span> spans) {
  if (spans.isEmpty) return const [];
  final sorted = [...spans]..sort((a, b) => a.start.compareTo(b.start));
  final merged = <_Span>[sorted.first];
  for (final span in sorted.skip(1)) {
    final last = merged.last;
    if (!span.start.isAfter(last.end)) {
      if (span.end.isAfter(last.end)) {
        merged[merged.length - 1] = _Span(last.start, span.end);
      }
    } else {
      merged.add(span);
    }
  }
  return merged;
}

List<_Span> _subtract(List<_Span> spans, List<_Span> holes) {
  if (spans.isEmpty || holes.isEmpty) return spans;
  final out = <_Span>[];
  for (final span in spans) {
    var cursor = span.start;
    for (final hole in holes) {
      if (!hole.end.isAfter(cursor)) continue;
      if (!hole.start.isBefore(span.end)) break;
      if (hole.start.isAfter(cursor)) out.add(_Span(cursor, hole.start));
      if (hole.end.isAfter(cursor)) cursor = hole.end;
      if (!cursor.isBefore(span.end)) break;
    }
    if (cursor.isBefore(span.end)) out.add(_Span(cursor, span.end));
  }
  return out;
}

int _totalMs(List<_Span> spans) => spans.fold(
  0,
  (sum, span) => sum + span.end.difference(span.start).inMilliseconds,
);

class _Span {
  const _Span(this.start, this.end);

  final DateTime start;
  final DateTime end;
}
