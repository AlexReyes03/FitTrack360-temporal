import 'package:fit_track_360/features/workouts/presentation/widgets/workout_number_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget host(TextEditingController weight, TextEditingController reps) =>
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              WorkoutStepperField(
                label: 'Repeticiones',
                controller: reps,
                fieldKey: const Key('reps'),
                inputFormatters: WorkoutInputFormatters.integer,
                decrementTooltip: 'Disminuir repeticiones',
                incrementTooltip: 'Aumentar repeticiones',
              ),
              WorkoutStepperField(
                label: 'Peso (kg)',
                controller: weight,
                fieldKey: const Key('weight'),
                inputFormatters: WorkoutInputFormatters.decimal,
                decrementTooltip: 'Disminuir peso',
                incrementTooltip: 'Aumentar peso',
              ),
            ],
          ),
        ),
      );

  testWidgets(
    'Refs #294: al enfocar el peso se selecciona todo (escribir 100 no deja «0100»)',
    (tester) async {
      final weight = TextEditingController(text: '0');
      final reps = TextEditingController(text: '10');
      addTearDown(weight.dispose);
      addTearDown(reps.dispose);
      await tester.pumpWidget(host(weight, reps));

      await tester.tap(find.byKey(const Key('weight')));
      await tester.pumpAndSettle();

      expect(
        weight.selection,
        const TextSelection(baseOffset: 0, extentOffset: 1),
      );
    },
  );

  testWidgets('Refs #294: Repeticiones también selecciona todo al enfocar', (
    tester,
  ) async {
    final weight = TextEditingController(text: '0');
    final reps = TextEditingController(text: '10');
    addTearDown(weight.dispose);
    addTearDown(reps.dispose);
    await tester.pumpWidget(host(weight, reps));

    await tester.tap(find.byKey(const Key('reps')));
    await tester.pumpAndSettle();
    expect(reps.selection, const TextSelection(baseOffset: 0, extentOffset: 2));
  });
}
