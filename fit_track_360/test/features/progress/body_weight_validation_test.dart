import 'package:fit_track_360/features/progress/domain/body_weight_validation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('acepta punto o coma decimal', () {
    expect(validateBodyWeightKg('74.2').weightKg, 74.2);
    expect(validateBodyWeightKg(' 73,8 ').weightKg, 73.8);
    expect(validateBodyWeightKg('74.2').error, isNull);
  });

  test('vacío pide capturar el peso', () {
    final result = validateBodyWeightKg('   ');
    expect(result.weightKg, isNull);
    expect(result.error, 'Ingresa tu peso en kg para guardar la medición.');
  });

  test('rechaza texto, cero, negativos, no finitos y fuera de rango', () {
    for (final input in [
      'abc',
      '0',
      '-70',
      'NaN',
      'Infinity',
      '1e400',
      '19.9',
      '500.1',
      '74..2',
      '7,4,2',
    ]) {
      final result = validateBodyWeightKg(input);
      expect(result.weightKg, isNull, reason: input);
      expect(
        result.error,
        'Ingresa un peso válido entre 20 y 500 kg.',
        reason: input,
      );
    }
  });

  test('los límites 20 y 500 son válidos', () {
    expect(validateBodyWeightKg('20').weightKg, 20);
    expect(validateBodyWeightKg('500').weightKg, 500);
    expect(BodyWeightLimits.minKg, 20);
    expect(BodyWeightLimits.maxKg, 500);
  });

  group('medidas opcionales con las cotas del API (AUD-08)', () {
    test('coinciden con BODY_METRIC_LIMITS', () {
      expect(BodyMetricLimits.maxBodyFatPercent, 100);
      expect(BodyMetricLimits.maxWaistCm, 300);
    });

    test('grasa corporal: vacía es válida, de 0 a 100', () {
      expect(validateBodyFatPercent('  '), (value: null, error: null));
      expect(validateBodyFatPercent('0').value, 0);
      expect(validateBodyFatPercent('18,5').value, 18.5);
      expect(validateBodyFatPercent('100').value, 100);
      for (final input in ['100.01', '-1', 'abc', '1e3']) {
        expect(validateBodyFatPercent(input).error, kBodyFatInvalidError);
      }
    });

    test('cintura: mayor a 0 y hasta 300 cm', () {
      expect(validateWaistCm(''), (value: null, error: null));
      expect(validateWaistCm('81,5').value, 81.5);
      expect(validateWaistCm('300').value, 300);
      for (final input in ['300.01', '301', '0', '-5', 'abc']) {
        final result = validateWaistCm(input);
        expect(result.value, isNull, reason: input);
        expect(result.error, kWaistInvalidError, reason: input);
      }
    });
  });
}
