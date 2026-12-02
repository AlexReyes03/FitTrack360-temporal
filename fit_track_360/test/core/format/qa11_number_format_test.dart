import 'package:fit_track_360/app/app.dart';
import 'package:fit_track_360/core/format/app_format.dart';
import 'package:fit_track_360/core/units/measurement_units.dart';
import 'package:fit_track_360/features/workouts/presentation/workout_detail_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// QA-11 (H-13): formatos numéricos del glosario (`docs/copy/glosario.md`,
/// es-MX: coma para miles y punto decimal, igual que [AppFormat]).
void main() {
  const kg = MeasurementUnits();
  const lb = MeasurementUnits(weight: WeightUnit.lb);

  group('peso y volumen con separador de miles', () {
    test('el volumen grande lleva coma de miles y no parte la línea', () {
      expect(formatKg(1000800, units: kg), '1,000,800 kg');
      expect(formatKg(12500.5, units: kg), '12,500.5 kg');
    });

    test('los pesos de menos de mil quedan igual', () {
      expect(formatKg(999, units: kg), '999 kg');
      expect(kg.formatWeight(70.5), '70.5 kg');
      expect(kg.formatWeight(60), '60.0 kg');
    });

    test('en lb también agrupa los miles', () {
      expect(lb.formatWeight(1000), '2,204.6 lb');
    });

    test('coincide con AppFormat.number', () {
      expect(formatKg(1000800, units: kg), '${AppFormat.number(1000800)} kg');
    });
  });

  group('duración', () {
    test('horas exactas sin «0 min»', () {
      expect(formatDuration(const Duration(hours: 1)), '1 h');
      expect(formatDuration(const Duration(hours: 2)), '2 h');
    });

    test('horas y minutos', () {
      expect(formatDuration(const Duration(hours: 1, minutes: 5)), '1 h 5 min');
    });

    test('menos de una hora', () {
      expect(formatDuration(const Duration(minutes: 45)), '45 min');
    });
  });

  testWidgets(
    'el contador de caracteres usa el mismo formato que AppFormat (es-MX)',
    (tester) async {
      late MaterialLocalizations l10n;
      await tester.pumpWidget(
        MaterialApp(
          locale: fitTrackLocale,
          supportedLocales: fitTrackSupportedLocales,
          localizationsDelegates: fitTrackLocalizationsDelegates,
          home: Builder(
            builder: (context) {
              l10n = MaterialLocalizations.of(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(
        l10n.remainingTextFieldCharacterCount(1000),
        'Quedan ${AppFormat.number(1000)} caracteres',
      );
    },
  );
}
