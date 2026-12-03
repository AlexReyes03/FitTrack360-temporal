import 'package:fit_track_360/core/units/measurement_units.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const metric = MeasurementUnits.metric;
  const imperial = MeasurementUnits(
    weight: WeightUnit.lb,
    distance: DistanceUnit.mi,
  );

  group('factores de conversión', () {
    test('usa las definiciones exactas de libra y milla', () {
      expect(MeasurementUnits.kgPerLb, 0.45359237);
      expect(MeasurementUnits.kmPerMi, 1.609344);
    });

    test('métrico no convierte', () {
      expect(metric.weightFromKg(70.5), 70.5);
      expect(metric.weightToKg(70.5), 70.5);
      expect(metric.distanceFromKm(5), 5);
      expect(metric.distanceToKm(5), 5);
    });

    test('kg → lb sin redondear', () {
      expect(imperial.weightFromKg(1), closeTo(2.2046226, 1e-6));
      expect(imperial.weightFromKg(70.5), closeTo(155.42589, 1e-4));
    });

    test('km → mi sin redondear', () {
      expect(imperial.distanceFromKm(1.609344), closeTo(1, 1e-9));
      expect(imperial.distanceFromKm(5), closeTo(3.1068560, 1e-6));
    });
  });

  group('captura (unidad elegida → métrico para el API)', () {
    test('lb → kg no redondea: el único redondeo es el de presentación', () {
      expect(imperial.weightToKg(150), closeTo(68.0388555, 1e-6));
      expect(imperial.weightToKg(155.4), closeTo(70.4882543, 1e-6));
      expect(imperial.weightToKg(0), 0);
    });

    test(
      'QA UX-14: 180 lb se ve como 81.6 kg (no 81.7 por doble redondeo)',
      () {
        final kg = imperial.weightToKg(180);
        expect(metric.formatWeight(kg), '81.6 kg');
        expect(imperial.formatWeight(kg), '180.0 lb');
      },
    );

    test('mi → km redondea a 3 decimales (metros)', () {
      expect(imperial.distanceToKm(1), 1.609);
      expect(imperial.distanceToKm(3.1), 4.989);
    });

    test('el viaje de ida y vuelta conserva el valor mostrado', () {
      for (final lb in [100.0, 150.0, 155.4, 220.5, 301.7]) {
        final kg = imperial.weightToKg(lb);
        expect(imperial.weightNumber(kg), lb.toStringAsFixed(1));
      }
    });

    test('parseWeightToKg acepta coma o punto y devuelve kg', () {
      expect(imperial.parseWeightToKg('150'), closeTo(68.0388555, 1e-6));
      expect(imperial.parseWeightToKg(' 155,4 '), closeTo(70.4882543, 1e-6));
      expect(metric.parseWeightToKg('70,5'), 70.5);
      expect(metric.parseWeightToKg(''), isNull);
      expect(metric.parseWeightToKg('abc'), isNull);
      expect(metric.parseWeightToKg('NaN'), isNull);
    });

    test('parseDistanceToKm acepta coma o punto y devuelve km', () {
      expect(imperial.parseDistanceToKm('1'), 1.609);
      expect(metric.parseDistanceToKm('5,25'), 5.25);
      expect(metric.parseDistanceToKm(' '), isNull);
    });
  });

  group('captura de series (texto editable en la unidad elegida)', () {
    test('weightInput usa el redondeo de presentación (1 decimal)', () {
      expect(metric.weightInput(60), '60');
      expect(metric.weightInput(62.5), '62.5');
      expect(metric.weightInput(62.25), '62.3');
      expect(metric.weightInput(45.36), '45.4');
      expect(metric.weightInput(0), '0');
      expect(imperial.weightInput(60), '132.3');
      expect(imperial.weightInput(45.359237), '100');
      // Igual que formatWeight (lo que muestra «Anterior»), sin el símbolo.
      expect(
        metric.formatWeight(45.36, trimZero: true),
        '${metric.weightInput(45.36)} kg',
      );
    });

    test(
      'ida y vuelta sin pérdida: sin tocar el campo vuelve el kg original',
      () {
        for (var cents = 0; cents <= 100000; cents += 7) {
          final kg = cents / 100;
          for (final units in [metric, imperial]) {
            expect(
              units.weightInputToKg(units.weightInput(kg), originalKg: kg),
              kg,
              reason: '$kg kg con ${units.weightSymbol}',
            );
          }
        }
      },
    );

    test('weightInputToKg convierte lo que se escribió si cambió', () {
      expect(metric.weightInputToKg('47.5', originalKg: 45.36), 47.5);
      expect(metric.weightInputToKg(' 45.4 ', originalKg: 45.36), 45.36);
      expect(
        imperial.weightInputToKg('135', originalKg: 60),
        closeTo(61.2349700, 1e-6),
      );
      expect(imperial.weightInputToKg('135'), closeTo(61.2349700, 1e-6));
      expect(metric.weightInputToKg(''), isNull);
    });

    test('incremento del stepper según la unidad', () {
      expect(metric.weightStep, 2.5);
      expect(imperial.weightStep, 5);
    });

    test('máximo capturable en la unidad elegida, sin pasarse del límite', () {
      expect(metric.maxWeightInput(1000), 1000);
      expect(metric.maxWeightInputText(1000), '1000');
      // 1000 kg = 2204.62 lb: se anuncia 2204.6, 1 decimal hacia abajo.
      expect(imperial.maxWeightInput(1000), 2204.6);
      expect(imperial.maxWeightInputText(1000), '2204.6');
      expect(
        imperial.weightToKg(imperial.maxWeightInput(1000)),
        lessThanOrEqualTo(1000),
      );
    });
  });

  group('formato de peso', () {
    test('1 decimal con símbolo de la unidad', () {
      expect(metric.formatWeight(70.5), '70.5 kg');
      expect(metric.formatWeight(70), '70.0 kg');
      expect(imperial.formatWeight(70.5), '155.4 lb');
    });

    test('redondeo explícito: mitad hacia arriba en 1 decimal', () {
      // 0.25 y 0.75 son exactos en binario: se ve el criterio, no el ruido.
      expect(metric.formatWeight(70.25), '70.3 kg');
      expect(metric.formatWeight(70.75), '70.8 kg');
      expect(metric.formatWeight(-0.25), '-0.3 kg');
    });

    test('trimZero quita «.0» para enteros', () {
      expect(metric.formatWeight(60, trimZero: true), '60 kg');
      expect(metric.formatWeight(62.5, trimZero: true), '62.5 kg');
      expect(imperial.formatWeight(45.359237, trimZero: true), '100 lb');
    });

    test('weightNumber sin símbolo y sin «-0.0»', () {
      expect(imperial.weightNumber(70.5), '155.4');
      expect(metric.weightNumber(-0.01), '0.0');
    });

    test('formatWeightDelta pone signo y no muestra «-0.0» (QA-13)', () {
      expect(metric.formatWeightDelta(0.4), '+0.4 kg');
      // Menos tipográfico (U+2212), no guion.
      expect(metric.formatWeightDelta(-1.44), '\u22121.4 kg');
      // Cero sin decimal sobrante ni signo.
      expect(metric.formatWeightDelta(0.04), '0 kg');
      expect(metric.formatWeightDelta(-0.04), '0 kg');
      expect(imperial.formatWeightDelta(0), '0 lb');
      expect(imperial.formatWeightDelta(-1), '\u22122.2 lb');
      expect(metric.formatWeightDelta(2), '+2 kg');
      expect(metric.formatWeightDelta(-1500), '\u22121,500 kg');
      expect(metric.formatWeightDelta(-1), isNot(contains('-')));
    });

    test('símbolos', () {
      expect(metric.weightSymbol, 'kg');
      expect(imperial.weightSymbol, 'lb');
      expect(metric.distanceSymbol, 'km');
      expect(imperial.distanceSymbol, 'mi');
    });
  });

  group('formato de distancia', () {
    test('2 decimales con símbolo', () {
      expect(metric.formatDistance(5), '5.00 km');
      expect(imperial.formatDistance(5), '3.11 mi');
    });
  });

  group('igualdad', () {
    test('es un value object', () {
      expect(
        const MeasurementUnits(weight: WeightUnit.lb),
        const MeasurementUnits(weight: WeightUnit.lb),
      );
      expect(metric == imperial, isFalse);
      expect(
        const MeasurementUnits(weight: WeightUnit.lb).hashCode,
        const MeasurementUnits(weight: WeightUnit.lb).hashCode,
      );
    });
  });

  group('volumen (Σ peso mostrado × repeticiones)', () {
    test('QA UX-14: 100 kg × 8 en lb cuadra con la serie de 220.5 lb', () {
      expect(imperial.weightVolume([(100, 8)]), 1764);
      expect(
        imperial.formatWeightVolume(imperial.weightVolume([(100, 8)])),
        '1,764 lb',
      );
    });

    test('suma cada serie con su peso redondeado a 1 decimal', () {
      // 60 kg → 132.3 lb; 132.3 × 10 + 220.5 × 10 = 3528 (no 3527.4).
      expect(imperial.weightVolume([(100, 5), (100, 5), (60, 10)]), 3528);
      expect(metric.weightVolume([(100, 5), (60, 10)]), 1100);
    });

    test('las series sin peso no suman volumen', () {
      expect(metric.weightVolume([(null, 12), (62.5, 2)]), 125);
      expect(metric.formatWeightVolume(125), '125 kg');
      expect(metric.formatWeightVolume(62.5), '62.5 kg');
    });
  });
}
