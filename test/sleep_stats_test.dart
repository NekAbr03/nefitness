import 'package:flutter_test/flutter_test.dart';
import 'package:ne_fitness/core/sleep_stats.dart';

void main() {
  final dayStart = DateTime(2026, 11, 20);
  final dayEnd = DateTime(2026, 11, 21);

  SleepRecord record(
    SleepKind kind,
    DateTime start,
    DateTime end, {
    String source = 'Sleep as Android',
  }) {
    return SleepRecord(source: source, kind: kind, start: start, end: end);
  }

  SleepStats aggregate(List<SleepRecord> records) {
    return aggregateSleep(records, dayStart: dayStart, dayEnd: dayEnd);
  }

  group('Сон из Health Connect', () {
    test('фазы важнее сессии: 4:21 в постели против 3:27 сна', () {
      final stats = aggregate([
        record(
          SleepKind.session,
          DateTime(2026, 11, 19, 22),
          DateTime(2026, 11, 20, 2, 21),
        ),
        record(
          SleepKind.asleep,
          DateTime(2026, 11, 19, 22),
          DateTime(2026, 11, 19, 23, 30),
        ),
        record(
          SleepKind.asleep,
          DateTime(2026, 11, 19, 23, 30),
          DateTime(2026, 11, 20, 0, 30),
        ),
        record(
          SleepKind.asleep,
          DateTime(2026, 11, 20, 0, 30),
          DateTime(2026, 11, 20, 1, 27),
        ),
        record(
          SleepKind.awake,
          DateTime(2026, 11, 20, 1, 27),
          DateTime(2026, 11, 20, 2, 21),
        ),
      ]);

      expect(stats.minutes, 207); // 3 ч 27 мин
      expect(stats.start, DateTime(2026, 11, 19, 22));
      expect(stats.end, DateTime(2026, 11, 20, 2, 21));
    });

    test('общая фаза и детальные фазы не складываются дважды', () {
      final stats = aggregate([
        record(
          SleepKind.session,
          DateTime(2026, 11, 19, 23),
          DateTime(2026, 11, 20, 7),
        ),
        record(
          SleepKind.asleep,
          DateTime(2026, 11, 19, 23),
          DateTime(2026, 11, 20, 7),
        ),
        record(
          SleepKind.deep,
          DateTime(2026, 11, 19, 23),
          DateTime(2026, 11, 20, 1),
        ),
        record(
          SleepKind.light,
          DateTime(2026, 11, 20, 1),
          DateTime(2026, 11, 20, 6),
        ),
        record(
          SleepKind.rem,
          DateTime(2026, 11, 20, 6),
          DateTime(2026, 11, 20, 7),
        ),
      ]);

      expect(stats.minutes, 480); // 8 ч, а не 16
    });

    test('сессия без фаз вычитает бодрствование', () {
      final stats = aggregate([
        record(
          SleepKind.session,
          DateTime(2026, 11, 19, 22),
          DateTime(2026, 11, 20, 2, 21),
        ),
        record(
          SleepKind.awake,
          DateTime(2026, 11, 20, 1, 27),
          DateTime(2026, 11, 20, 2, 21),
        ),
      ]);

      expect(stats.minutes, 207);
    });

    test('сессия без фаз и без бодрствования считается целиком', () {
      final stats = aggregate([
        record(
          SleepKind.session,
          DateTime(2026, 11, 19, 22),
          DateTime(2026, 11, 20, 2, 21),
        ),
      ]);

      expect(stats.minutes, 261);
    });

    test('дубли одной ночи из разных приложений не суммируются', () {
      final stats = aggregate([
        record(
          SleepKind.session,
          DateTime(2026, 11, 19, 22),
          DateTime(2026, 11, 20, 6),
          source: 'GadgetBridge',
        ),
        record(
          SleepKind.session,
          DateTime(2026, 11, 19, 22),
          DateTime(2026, 11, 20, 6),
          source: 'Google Fit',
        ),
      ]);

      expect(stats.minutes, 480);
    });

    test('фазы одного источника важнее чужой сессии', () {
      final stats = aggregate([
        record(
          SleepKind.session,
          DateTime(2026, 11, 19, 22),
          DateTime(2026, 11, 20, 2, 21),
          source: 'GadgetBridge',
        ),
        record(
          SleepKind.asleep,
          DateTime(2026, 11, 19, 22),
          DateTime(2026, 11, 20, 1, 27),
          source: 'Sleep as Android',
        ),
        record(
          SleepKind.session,
          DateTime(2026, 11, 19, 22),
          DateTime(2026, 11, 20, 2, 21),
          source: 'Sleep as Android',
        ),
      ]);

      expect(stats.minutes, 207);
    });

    test('ночь и дневной сон складываются', () {
      final stats = aggregate([
        record(
          SleepKind.session,
          DateTime(2026, 11, 19, 22),
          DateTime(2026, 11, 20, 2, 21),
        ),
        record(
          SleepKind.asleep,
          DateTime(2026, 11, 19, 22),
          DateTime(2026, 11, 20, 1, 27),
        ),
        record(
          SleepKind.session,
          DateTime(2026, 11, 20, 14),
          DateTime(2026, 11, 20, 15),
        ),
        record(
          SleepKind.asleep,
          DateTime(2026, 11, 20, 14),
          DateTime(2026, 11, 20, 15),
        ),
      ]);

      expect(stats.minutes, 267); // 3:27 + 1:00
      expect(stats.start, DateTime(2026, 11, 19, 22));
      expect(stats.end, DateTime(2026, 11, 20, 15));
    });

    test('сон, закончившийся вчера, не попадает в сегодня', () {
      final stats = aggregate([
        record(
          SleepKind.session,
          DateTime(2026, 11, 19, 14),
          DateTime(2026, 11, 19, 15),
        ),
        record(
          SleepKind.asleep,
          DateTime(2026, 11, 19, 14),
          DateTime(2026, 11, 19, 15),
        ),
      ]);

      expect(stats.minutes, isNull);
    });

    test('фазы без сессии: вчерашний утренний сон отбрасывается', () {
      final stats = aggregate([
        record(
          SleepKind.asleep,
          DateTime(2026, 11, 19, 7),
          DateTime(2026, 11, 19, 8),
        ),
        record(
          SleepKind.asleep,
          DateTime(2026, 11, 19, 23),
          DateTime(2026, 11, 19, 23, 30),
        ),
        record(
          SleepKind.asleep,
          DateTime(2026, 11, 20, 0),
          DateTime(2026, 11, 20, 7),
        ),
      ]);

      expect(stats.minutes, 450); // 7:30
      expect(stats.start, DateTime(2026, 11, 19, 23));
      expect(stats.end, DateTime(2026, 11, 20, 7));
    });

    test('время в постели без фаз вычитает бодрствование', () {
      final stats = aggregate([
        record(
          SleepKind.inBed,
          DateTime(2026, 11, 19, 22),
          DateTime(2026, 11, 20, 7),
        ),
        record(
          SleepKind.awake,
          DateTime(2026, 11, 20, 2),
          DateTime(2026, 11, 20, 2, 30),
        ),
      ]);

      expect(stats.minutes, 510);
    });
  });
}
