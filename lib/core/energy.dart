import '../data/models/enums.dart';

/// Расчёт базального метаболизма и суточного расхода.
///
/// Правило приложения: если есть процент жира из замеров — используем
/// Katch-McArdle (точнее при известной мышечной массе), иначе — формулу
/// Миффлина — Сан Жеора. BMR, введённый руками с умных весов, имеет
/// приоритет над расчётным.
class EnergyCalculator {
  const EnergyCalculator._();

  /// Миффлин — Сан Жеор.
  static double mifflinStJeorBmr({
    required Sex sex,
    required double weightKg,
    required double heightCm,
    required int age,
  }) {
    final base = 10 * weightKg + 6.25 * heightCm - 5 * age;
    return sex == Sex.male ? base + 5 : base - 161;
  }

  /// Katch-McArdle по сухой массе тела.
  static double katchMcArdleBmr({
    required double weightKg,
    required double bodyFatPct,
  }) {
    final leanMassKg = weightKg * (1 - bodyFatPct / 100);
    return 370 + 21.6 * leanMassKg;
  }

  /// Сухая масса тела в кг (без жира).
  static double leanMassKg({
    required double weightKg,
    required double bodyFatPct,
  }) => weightKg * (1 - bodyFatPct / 100);

  /// Итоговый BMR: ручное значение → Katch-McArdle → Миффлин.
  static double resolveBmr({
    required Sex sex,
    required double weightKg,
    double? heightCm,
    int? age,
    double? bodyFatPct,
    double? manualBmrKcal,
  }) {
    if (manualBmrKcal != null && manualBmrKcal > 0) return manualBmrKcal;
    if (bodyFatPct != null && bodyFatPct > 0 && bodyFatPct < 75) {
      return katchMcArdleBmr(weightKg: weightKg, bodyFatPct: bodyFatPct);
    }
    if (heightCm != null && heightCm > 0 && age != null && age > 0) {
      return mifflinStJeorBmr(
        sex: sex,
        weightKg: weightKg,
        heightCm: heightCm,
        age: age,
      );
    }
    // Совсем нет данных: приближение 22 ккал на кг веса.
    return weightKg * 22;
  }

  /// Общий расход = BMR × коэффициент активности + активные калории.
  static double totalDailyExpenditure({
    required double bmrKcal,
    required double activityFactor,
    double activeKcal = 0,
  }) => bmrKcal * activityFactor + activeKcal;

  /// Попадание в коридор дефицита: цель ± [toleranceKcal].
  static bool inDeficitCorridor({
    required double actualDeficitKcal,
    required int targetDeficitKcal,
    int toleranceKcal = 150,
  }) => (actualDeficitKcal - targetDeficitKcal).abs() <= toleranceKcal;
}
