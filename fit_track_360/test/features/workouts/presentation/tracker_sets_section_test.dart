import 'package:fit_track_360/core/units/measurement_units.dart';
import 'package:fit_track_360/features/workouts/domain/exercise_reference.dart';
import 'package:fit_track_360/features/workouts/presentation/widgets/tracker_sets_section.dart';
import 'package:flutter/material.dart';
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
                  errorText: 'Peso: de 0 a 1000 kg',
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('Peso: de 0 a 1000 kg'), findsOneWidget);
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
}
