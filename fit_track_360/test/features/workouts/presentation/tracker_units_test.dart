import 'package:fit_track_360/core/units/measurement_units.dart';
import 'package:fit_track_360/features/workouts/domain/tracker_location_provider.dart';
import 'package:fit_track_360/features/workouts/domain/workout_session_draft.dart';
import 'package:fit_track_360/features/workouts/presentation/tracker_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fake_workouts_repository.dart';

const _pounds = MeasurementUnits(weight: WeightUnit.lb);

class _NoLocation implements TrackerLocationProvider {
  @override
  Future<TrackerGpsFix?> getApproximateLocation() async => null;
}

final _repeated = WorkoutSessionDraft(
  startedAt: DateTime.utc(2026, 11, 12),
  exercises: const [
    PlannedExercise(
      exerciseId: '0001',
      exerciseName: 'Sentadilla',
      position: 0,
      targetSets: 2,
      targetReps: 5,
    ),
  ],
  sets: const [
    PlannedSet(exerciseId: '0001', order: 1, weightKg: 100, reps: 5),
    PlannedSet(exerciseId: '0001', order: 2, weightKg: 102.5, reps: 3),
  ],
);

TrackerViewModel _vm(
  FakeWorkoutsRepository repo, {
  MeasurementUnits units = _pounds,
}) => TrackerViewModel.plan(
  repository: repo,
  locationProvider: _NoLocation(),
  exercises: TrackerExercisePlan.listFromDraft(_repeated),
  autoStartSessionTimer: false,
  now: () => DateTime.utc(2026, 11, 12, 12),
  units: units,
);

void main() {
  test('una sesión repetida precarga el peso en lb', () {
    final vm = _vm(FakeWorkoutsRepository(sessions: const []));
    addTearDown(vm.dispose);

    expect(vm.units, _pounds);
    expect(vm.setItems.map((s) => s.weightText), ['220.46', '225.97']);
  });

  test('con kg precarga el peso sin convertir', () {
    final vm = _vm(
      FakeWorkoutsRepository(sessions: const []),
      units: MeasurementUnits.metric,
    );
    addTearDown(vm.dispose);

    expect(vm.setItems.map((s) => s.weightText), ['100', '102.5']);
  });

  test('finalizar sin tocar el peso guarda los kg originales', () async {
    final repo = FakeWorkoutsRepository(sessions: const []);
    final vm = _vm(repo);
    addTearDown(vm.dispose);
    vm.toggleSetCompleted(0);
    vm.toggleSetCompleted(1);

    await vm.finishSession();

    expect(
      (repo.createdPayloads.single['sets'] as List).map((s) => s['weight']),
      [100.0, 102.5],
    );
  });

  test('lo capturado en lb se envía en kg', () async {
    final repo = FakeWorkoutsRepository(sessions: const []);
    final vm = _vm(repo);
    addTearDown(vm.dispose);
    vm.setWeightText(0, '135');
    vm.toggleSetCompleted(0);

    await vm.finishSession();

    expect(
      (repo.createdPayloads.single['sets'] as List).single['weight'],
      61.23,
    );
  });

  test('los botones −/+ avanzan de 5 en 5 lb', () {
    final vm = _vm(FakeWorkoutsRepository(sessions: const []));
    addTearDown(vm.dispose);
    vm.setWeightText(0, '');

    vm.incrementWeight(0);
    vm.incrementWeight(0);
    expect(vm.setItems.first.weightText, '10');
    vm.decrementWeight(0);
    expect(vm.setItems.first.weightText, '5');
  });

  test('el límite de peso se valida y se anuncia en lb', () {
    final vm = _vm(FakeWorkoutsRepository(sessions: const []));
    addTearDown(vm.dispose);

    vm.setWeightText(0, '2204');
    expect(vm.setItems.first.hasWeightError, isFalse);
    vm.setWeightText(0, '2300');
    expect(vm.setItems.first.hasWeightError, isTrue);
    expect(vm.setItems.first.errorText, 'Peso: de 0 a 2204.6 lb');
  });
}
