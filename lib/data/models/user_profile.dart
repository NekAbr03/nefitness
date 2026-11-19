import 'package:flutter/foundation.dart';

import 'enums.dart';
import 'map_codec.dart';

/// Профиль пользователя — единственная строка (`id = 1`).
///
/// Здесь хранятся только «медленные» параметры тела и цели. Вес и процент жира
/// живут в замерах, а настройки провайдера — в отдельной таблице.
@immutable
class UserProfile {
  const UserProfile({
    this.id = singletonId,
    required this.sex,
    this.birthYear,
    this.heightCm,
    this.activityFactor = defaultActivityFactor,
    this.targetDeficitKcal = defaultTargetDeficitKcal,
    this.proteinGPerKg = defaultProteinGPerKg,
    this.manualBmrKcal,
    required this.createdAt,
    required this.updatedAt,
  });

  factory UserProfile.initial({DateTime? now}) {
    final stamp = now ?? DateTime.now();
    return UserProfile(sex: Sex.male, createdAt: stamp, updatedAt: stamp);
  }

  static const int singletonId = 1;
  static const double defaultActivityFactor = 1.375;
  static const int defaultTargetDeficitKcal = 400;
  static const double defaultProteinGPerKg = 1.8;

  static const Object _unset = Object();

  final int id;
  final Sex sex;
  final int? birthYear;
  final double? heightCm;

  /// Коэффициент активности для TDEE (1.2 — сидячий, 1.375 — лёгкая
  /// активность, 1.55 — средняя, 1.725 — высокая).
  final double activityFactor;

  /// Целевой дефицит в ккал/сутки (положительное число).
  final int targetDeficitKcal;

  /// Норма белка в граммах на килограмм веса.
  final double proteinGPerKg;

  /// BMR, который отдают умные весы. Приоритетнее расчётного.
  final double? manualBmrKcal;

  final DateTime createdAt;
  final DateTime updatedAt;

  int? ageAt(DateTime now) {
    final year = birthYear;
    if (year == null || year <= 0) return null;
    final age = now.year - year;
    if (age <= 0 || age > 120) return null;
    return age;
  }

  UserProfile copyWith({
    Sex? sex,
    Object? birthYear = _unset,
    Object? heightCm = _unset,
    double? activityFactor,
    int? targetDeficitKcal,
    double? proteinGPerKg,
    Object? manualBmrKcal = _unset,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return UserProfile(
      id: id,
      sex: sex ?? this.sex,
      birthYear: identical(birthYear, _unset)
          ? this.birthYear
          : asIntOrNull(birthYear),
      heightCm: identical(heightCm, _unset)
          ? this.heightCm
          : asDoubleOrNull(heightCm),
      activityFactor: activityFactor ?? this.activityFactor,
      targetDeficitKcal: targetDeficitKcal ?? this.targetDeficitKcal,
      proteinGPerKg: proteinGPerKg ?? this.proteinGPerKg,
      manualBmrKcal: identical(manualBmrKcal, _unset)
          ? this.manualBmrKcal
          : asDoubleOrNull(manualBmrKcal),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'sex': sex.code,
    'birth_year': birthYear,
    'height_cm': heightCm,
    'activity_factor': activityFactor,
    'target_deficit_kcal': targetDeficitKcal,
    'protein_g_per_kg': proteinGPerKg,
    'manual_bmr_kcal': manualBmrKcal,
    'created_at': dateToMs(createdAt),
    'updated_at': dateToMs(updatedAt),
  };

  factory UserProfile.fromMap(Map<String, Object?> map) => UserProfile(
    id: intOr(map['id'], singletonId),
    sex: Sex.fromCode(stringOrNull(map['sex'])),
    birthYear: intOrNull(map['birth_year']),
    heightCm: doubleOrNull(map['height_cm']),
    activityFactor: doubleOr(map['activity_factor'], defaultActivityFactor),
    targetDeficitKcal: intOr(
      map['target_deficit_kcal'],
      defaultTargetDeficitKcal,
    ),
    proteinGPerKg: doubleOr(map['protein_g_per_kg'], defaultProteinGPerKg),
    manualBmrKcal: doubleOrNull(map['manual_bmr_kcal']),
    createdAt: dateFrom(map['created_at']),
    updatedAt: dateFrom(map['updated_at']),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UserProfile &&
          other.id == id &&
          other.sex == sex &&
          other.birthYear == birthYear &&
          other.heightCm == heightCm &&
          other.activityFactor == activityFactor &&
          other.targetDeficitKcal == targetDeficitKcal &&
          other.proteinGPerKg == proteinGPerKg &&
          other.manualBmrKcal == manualBmrKcal &&
          other.createdAt == createdAt &&
          other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(
    id,
    sex,
    birthYear,
    heightCm,
    activityFactor,
    targetDeficitKcal,
    proteinGPerKg,
    manualBmrKcal,
    createdAt,
    updatedAt,
  );
}
