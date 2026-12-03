import 'package:fit_track_360/core/units/measurement_units.dart';
import 'package:fit_track_360/features/progress/domain/body_weight_validation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const pounds = MeasurementUnits(weight: WeightUnit.lb);

  test(
    'en lb convierte a kg antes de guardar (150 lb → 68.0389 kg, sin redondeo)',
    () {
      final result = validateBodyWeight('150', pounds);
      expect(result.error, isNull);
      expect(result.weightKg, closeTo(68.0388555, 1e-6));
      expect(
        validateBodyWeight('155,4', pounds).weightKg,
        closeTo(70.4882543, 1e-6),
      );
    },
  );

  test(
    'QA UX-14: 180 lb no se redondea al guardar (un solo redondeo al mostrar)',
    () {
      final kg = validateBodyWeight('180', pounds).weightKg!;
      // Exacto: 180 × 0.45359237 = 81.6466266 kg. Guardarlo como 81.65 y
      // redondear otra vez al mostrar daba 81.7 kg.
      expect(kg, closeTo(81.6466266, 1e-9));
      expect(MeasurementUnits.metric.formatWeight(kg), '81.6 kg');
      expect(pounds.formatWeight(kg), '180.0 lb');
    },
  );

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
      'Ingresa tu peso en lb para guardar la medición.',
    );
    const range = 'Ingresa un peso válido entre 44.1 y 1102.3 lb.';
    // 44 lb = 19.96 kg (debajo de 20 kg); 1103 lb = 500.31 kg.
    expect(validateBodyWeight('44', pounds).error, range);
    expect(validateBodyWeight('1103', pounds).error, range);
    expect(validateBodyWeight('abc', pounds).error, range);
    expect(
      validateBodyWeight('44.1', pounds).weightKg,
      closeTo(20.0034235, 1e-6),
    );
    expect(
      validateBodyWeight('1102.3', pounds).weightKg,
      closeTo(499.9948695, 1e-6),
    );
  });
}
