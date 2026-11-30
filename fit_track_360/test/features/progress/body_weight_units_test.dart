import 'package:fit_track_360/core/units/measurement_units.dart';
import 'package:fit_track_360/features/progress/domain/body_weight_validation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const pounds = MeasurementUnits(weight: WeightUnit.lb);

  test('en lb convierte a kg antes de guardar (150 lb → 68.04 kg)', () {
    final result = validateBodyWeight('150', pounds);
    expect(result.error, isNull);
    expect(result.weightKg, 68.04);
    expect(validateBodyWeight('155,4', pounds).weightKg, 70.49);
  });

  test('en kg se comporta igual que antes', () {
    expect(validateBodyWeight('74.2', MeasurementUnits.metric).weightKg, 74.2);
    expect(
      validateBodyWeight('', MeasurementUnits.metric).error,
      kBodyWeightRequiredError,
    );
    expect(
      validateBodyWeight('19.9', MeasurementUnits.metric).error,
      kBodyWeightInvalidError,
    );
  });

  test('en lb los mensajes y el rango usan libras', () {
    expect(
      validateBodyWeight(' ', pounds).error,
      'Ingresa tu peso en lb para guardar el check-in.',
    );
    const range = 'Ingresa un peso válido entre 44.1 y 1102.3 lb.';
    // 44 lb = 19.96 kg (debajo de 20 kg); 1103 lb = 500.31 kg.
    expect(validateBodyWeight('44', pounds).error, range);
    expect(validateBodyWeight('1103', pounds).error, range);
    expect(validateBodyWeight('abc', pounds).error, range);
    expect(validateBodyWeight('44.1', pounds).weightKg, 20);
    expect(validateBodyWeight('1102.3', pounds).weightKg, 499.99);
  });
}
