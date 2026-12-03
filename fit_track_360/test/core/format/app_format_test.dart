import 'package:fit_track_360/core/format/app_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppFormat.number (es-MX)', () {
    test('agrupa miles con coma y no muestra ceros sobrantes', () {
      expect(AppFormat.number(8450), '8,450');
      expect(AppFormat.number(10000), '10,000');
      expect(AppFormat.number(1234567), '1,234,567');
      expect(AppFormat.number(999), '999');
      expect(AppFormat.number(0), '0');
    });

    test('redondea a una décima por defecto y quita el ".0"', () {
      expect(AppFormat.number(60.0), '60');
      expect(AppFormat.number(60.04), '60');
      expect(AppFormat.number(60.46), '60.5');
      expect(AppFormat.number(1500.25), '1,500.3');
    });

    test('respeta maxDecimals y los negativos', () {
      expect(AppFormat.number(3.14159, maxDecimals: 2), '3.14');
      expect(AppFormat.number(2.5, maxDecimals: 0), '3');
      expect(AppFormat.number(-1250.5), '\u22121,250.5');
      expect(AppFormat.number(-0.01), '0');
    });
  });

  group('unidades', () {
    test('kcal y gramos con espacio y miles', () {
      expect(AppFormat.kcal(2150), '2,150 kcal');
      expect(AppFormat.grams(12.5), '12.5 g');
      expect(AppFormat.grams(120.0), '120 g');
    });

    test('progreso "actual / meta" con unidad', () {
      expect(
        AppFormat.progress(8450, 10000, unit: 'pasos'),
        '8,450 / 10,000 pasos',
      );
    });

    test('restante nunca muestra "Restan 0" ni negativos', () {
      expect(AppFormat.remaining(300, 2000, unit: 'kcal'), 'Restan 1,700 kcal');
      expect(AppFormat.remaining(2000, 2000, unit: 'kcal'), 'Meta alcanzada');
      expect(
        AppFormat.remaining(2250, 2000, unit: 'kcal'),
        'Excedes la meta por 250 kcal',
      );
    });
  });

  group('fechas y horas', () {
    final date = DateTime(2026, 4, 19, 7, 5);

    test('fecha corta sin año y fecha larga con año', () {
      expect(AppFormat.shortDate(date), '19 abr');
      expect(AppFormat.longDate(date), '19 abr 2026');
      expect(AppFormat.longDate(DateTime(2026, 9, 1)), '1 sep 2026');
    });

    test('fecha numérica dd/MM/aaaa para campos de captura', () {
      expect(AppFormat.numericDate(date), '19/04/2026');
    });

    test('hora en 24 h con dos dígitos de minutos', () {
      expect(AppFormat.time(date), '7:05');
      expect(AppFormat.time(DateTime(2026, 4, 19, 18, 30)), '18:30');
      expect(AppFormat.dateTime(date), '19 abr 2026, 7:05');
    });

    test('tiempo relativo por día calendario', () {
      final now = DateTime(2026, 4, 19, 10);
      expect(AppFormat.relativeDay(DateTime(2026, 4, 19, 1), now: now), 'Hoy');
      expect(
        AppFormat.relativeDay(DateTime(2026, 4, 18, 23), now: now),
        'Ayer',
      );
      expect(
        AppFormat.relativeDay(DateTime(2026, 4, 16, 9), now: now),
        'Hace 3 días',
      );
      expect(
        AppFormat.relativeDay(DateTime(2026, 4, 12), now: now),
        'Hace 7 días',
      );
      expect(
        AppFormat.relativeDay(DateTime(2026, 3, 1), now: now),
        '1 mar 2026',
      );
      expect(
        AppFormat.relativeDay(DateTime(2026, 4, 20), now: now),
        '20 abr 2026',
      );
    });

    test('fecha relativa con hora, igual en Inicio y en Entrenos (QA-07)', () {
      final now = DateTime(2026, 12, 1, 10);
      expect(
        AppFormat.relativeDateTime(DateTime(2026, 12, 1, 3, 39), now: now),
        'Hoy · 3:39',
      );
      expect(
        AppFormat.relativeDateTime(DateTime(2026, 11, 30, 18, 30), now: now),
        'Ayer · 18:30',
      );
      expect(
        AppFormat.relativeDateTime(DateTime(2026, 11, 10, 7, 5), now: now),
        '10 nov 2026 · 7:05',
      );
    });
  });

  group('plurales del glosario (QA-01)', () {
    test('count usa singular solo con 1', () {
      expect(AppFormat.count(1, 'serie', 'series'), '1 serie');
      expect(AppFormat.count(2, 'serie', 'series'), '2 series');
      expect(AppFormat.count(0, 'serie', 'series'), '0 series');
      expect(AppFormat.count(1200, 'paso', 'pasos'), '1,200 pasos');
    });

    test('sets: «1 serie», «2 series»', () {
      expect(AppFormat.sets(1), '1 serie');
      expect(AppFormat.sets(2), '2 series');
      expect(AppFormat.sets(0), '0 series');
    });
  });
}
