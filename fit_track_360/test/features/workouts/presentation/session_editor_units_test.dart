import 'package:fit_track_360/core/units/measurement_units.dart';
import 'package:fit_track_360/core/units/units_preference.dart';
import 'package:fit_track_360/features/workouts/domain/workout_session_draft.dart';
import 'package:fit_track_360/features/workouts/presentation/session_editor_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

const _pounds = MeasurementUnits(weight: WeightUnit.lb);

WorkoutSessionDraft _draft(List<double> weights) => WorkoutSessionDraft(
  startedAt: DateTime.utc(2026, 11, 10),
  exercises: const [
    PlannedExercise(
      exerciseId: '0001',
      exerciseName: 'Sentadilla',
      position: 0,
      targetSets: 1,
      targetReps: 5,
    ),
  ],
  sets: [
    for (var i = 0; i < weights.length; i++)
      PlannedSet(
        exerciseId: '0001',
        order: i + 1,
        weightKg: weights[i],
        reps: 5,
      ),
  ],
);

void main() {
  group('SessionEditorViewModel con kg (sin cambios)', () {
    test('muestra y guarda kg tal cual', () {
      final vm = SessionEditorViewModel(
        initial: _draft([60, 62.25]),
        units: MeasurementUnits.metric,
      );
      addTearDown(vm.dispose);

      expect(vm.weightLabel, 'Peso (kg)');
      // Se muestra con el redondeo de presentación (1 decimal) y, sin
      // tocarlo, se guarda el kg original con su precisión.
      expect(vm.blocks.single.sets.map((s) => s.weightText), ['60', '62.3']);
      expect(vm.sets.map((s) => s.weightKg), [60, 62.25]);

      vm.incrementWeight(0, 0);
      expect(vm.blocks.single.sets.first.weightText, '62.5');
    });
  });

  group('SessionEditorViewModel con lb', () {
    test('la etiqueta y los valores precargados están en lb', () {
      final vm = SessionEditorViewModel(
        initial: _draft([60, 100]),
        units: _pounds,
      );
      addTearDown(vm.dispose);

      expect(vm.weightLabel, 'Peso (lb)');
      expect(vm.blocks.single.sets.map((s) => s.weightText), [
        '132.3',
        '220.5',
      ]);
    });

    test('guardar sin tocar conserva los kg originales (sin pérdida)', () {
      final vm = SessionEditorViewModel(
        initial: _draft([60, 102.5, 37.13]),
        units: _pounds,
      );
      addTearDown(vm.dispose);

      expect(vm.sets.map((s) => s.weightKg), [60, 102.5, 37.13]);
    });

    test('lo capturado en lb se guarda en kg sin redondeo', () {
      final vm = SessionEditorViewModel(initial: _draft([0]), units: _pounds);
      addTearDown(vm.dispose);

      vm.setWeight(0, 0, '135');
      expect(vm.sets.single.weightKg, closeTo(61.2349700, 1e-6));

      vm.setWeight(0, 0, '155,4');
      expect(vm.sets.single.weightKg, closeTo(70.4882543, 1e-6));
    });

    test('los botones −/+ avanzan de 5 en 5 lb', () {
      final vm = SessionEditorViewModel(initial: _draft([0]), units: _pounds);
      addTearDown(vm.dispose);

      vm.incrementWeight(0, 0);
      vm.incrementWeight(0, 0);
      expect(vm.blocks.single.sets.single.weightText, '10');
      vm.decrementWeight(0, 0);
      expect(vm.blocks.single.sets.single.weightText, '5');
    });

    test('el límite de 1000 kg se valida y se anuncia en lb', () {
      final vm = SessionEditorViewModel(initial: _draft([0]), units: _pounds);
      addTearDown(vm.dispose);

      vm.setWeight(0, 0, '2204');
      expect(vm.weightError(0, 0), isNull);
      vm.setWeight(0, 0, '2300');
      expect(vm.weightError(0, 0), 'De 0 a 2,204.6 lb');
      expect(vm.isValid, isFalse);
    });
  });

  test('sin unidades explícitas usa la preferencia de la app', () {
    final previous = appUnitsPreference;
    addTearDown(() => appUnitsPreference = previous);
    appUnitsPreference = UnitsPreference()..update(_pounds);

    final vm = SessionEditorViewModel(initial: _draft([60]));
    addTearDown(vm.dispose);

    expect(vm.weightLabel, 'Peso (lb)');
    expect(vm.blocks.single.sets.single.weightText, '132.3');
  });
}
