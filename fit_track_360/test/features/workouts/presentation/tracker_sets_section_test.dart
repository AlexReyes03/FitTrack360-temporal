import 'package:fit_track_360/core/units/measurement_units.dart';
import 'package:fit_track_360/features/workouts/domain/exercise_reference.dart';
import 'package:fit_track_360/features/workouts/presentation/widgets/tracker_sets_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('muestra el texto de error de la serie, no solo el borde', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TrackerSetsSection(
              sets: [
                TrackerSetItem(
                  id: 'a',
                  order: 1,
                  weightText: 'Infinity',
                  repsText: '10',
                  hasWeightError: true,
                  errorText: 'Peso: de 0 a 1,000 kg',
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('Peso: de 0 a 1,000 kg'), findsOneWidget);
  });

  Widget host(MeasurementUnits units) => MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: TrackerSetsSection(
          units: units,
          sets: [
            TrackerSetItem(
              id: 'a',
              order: 1,
              weightText: '132.28',
              repsText: '10',
              previousReference: PreviousSetReference(
                performedAt: DateTime.utc(2026, 11, 10),
                weightKg: 60,
                reps: 10,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  testWidgets('UX-14: con lb la etiqueta y la referencia están en lb', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(const MeasurementUnits(weight: WeightUnit.lb)),
    );

    expect(find.text('Peso (lb)'), findsOneWidget);
    expect(find.text('Peso (kg)'), findsNothing);
    expect(find.text('Anterior: 132.3 lb × 10'), findsOneWidget);
  });

  testWidgets('Refs #281: Repeticiones va antes que Peso, como en el editor', (
    tester,
  ) async {
    await tester.pumpWidget(host(MeasurementUnits.metric));

    final reps = tester.getTopLeft(find.text('Repeticiones')).dy;
    final weight = tester.getTopLeft(find.text('Peso (kg)')).dy;
    expect(reps, lessThan(weight));
  });

  testWidgets(
    'QA UX-14: «Anterior: 100 lb × 10» cabe en una línea en un iPhone de 393 pt',
    (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              // Mismo margen lateral que la lista del tracker.
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: TrackerSetsSection(
                units: const MeasurementUnits(weight: WeightUnit.lb),
                sets: [
                  TrackerSetItem(
                    id: 'a',
                    order: 1,
                    weightText: '100',
                    repsText: '10',
                    previousReference: PreviousSetReference(
                      performedAt: DateTime.utc(2026, 11, 10),
                      weightKg: 45.359237,
                      reps: 10,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      final text = find.text('Anterior: 100 lb × 10');
      expect(text, findsOneWidget);
      final paragraph = tester.renderObject<RenderParagraph>(text);
      // Un solo renglón.
      expect(
        paragraph.size.height,
        lessThan(paragraph.getMinIntrinsicHeight(double.infinity) * 1.5),
      );
      // Va en su propia línea con todo el ancho de la serie (antes compartía
      // fila con «Serie 1» y dos controles de 48 pt y le quedaban ~90 pt).
      // La fuente de pruebas mide 1 em por carácter (~2× la del sistema), así
      // que con 240 pt el texto real (~120 pt a 12 pt) cabe con holgura.
      expect(paragraph.constraints.maxWidth, greaterThanOrEqualTo(240));
    },
  );
}
