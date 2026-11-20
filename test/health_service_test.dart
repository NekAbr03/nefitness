import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:ne_fitness/data/services/health_service.dart';

void main() {
  test('не запрашивает SLEEP_IN_BED, которого нет в mapToType плагина', () {
    expect(
      HealthService.readTypes,
      isNot(contains(HealthDataType.SLEEP_IN_BED)),
    );
    expect(HealthService.readTypes, contains(HealthDataType.SLEEP_SESSION));
    expect(HealthService.readTypes, contains(HealthDataType.SLEEP_DEEP));
    expect(HealthService.readTypes, contains(HealthDataType.STEPS));
  });
}
