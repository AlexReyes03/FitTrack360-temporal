import 'package:fit_track_360/core/units/measurement_units.dart';
import 'package:fit_track_360/features/workouts/domain/tracker_location_provider.dart';
import 'package:fit_track_360/features/workouts/domain/workout_set.dart';
import 'package:fit_track_360/features/workouts/domain/workout_session_draft.dart';
import 'package:fit_track_360/features/workouts/presentation/tracker_view_model.dart';
import 'package:fit_track_360/features/workouts/presentation/widgets/tracker_sets_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fake_workouts_repository.dart';

const _pounds = MeasurementUnits(weight: WeightUnit.lb);

class _NoLocation implements TrackerLocationProvider {
  @override
  Future<TrackerLocationResult> getApproximateLocation() async =>
      const TrackerLocationResult.failed(TrackerLocationIssue.unavailable);

  @override
  Future<TrackerLocationAccess> checkAccess() async =>
      TrackerLocationAccess.granted;

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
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
  WorkoutSessionDraft? draft,
}) => TrackerViewModel.plan(
  repository: repo,
  locationProvider: _NoLocation(),
  exercises: TrackerExercisePlan.listFromDraft(draft ?? _repeated),
  autoStartSessionTimer: false,
  now: () => DateTime.utc(2026, 11, 12, 12),
  units: units,
);

void main() {
  test('una sesión repetida precarga el peso en lb (1 decimal)', () {
    final vm = _vm(FakeWorkoutsRepository(sessions: const []));
    addTearDown(vm.dispose);

    expect(vm.units, _pounds);
    expect(vm.setItems.map((s) => s.weightText), ['220.5', '226']);
  });

  /// Sesión anterior de 45.36 kg (100 lb capturadas) que se va a repetir.
  final previous = fakeSession(
    id: 'anterior',
    sets: const [
      WorkoutSet(
        exerciseId: '0001',
        exerciseName: 'Sentadilla',
        order: 1,
        weightKg: 45.36,
        reps: 10,
      ),
    ],
  );
  final repeat4536 = WorkoutSessionDraft(
    startedAt: DateTime.utc(2026, 11, 12),
    exercises: const [
      PlannedExercise(
        exerciseId: '0001',
        exerciseName: 'Sentadilla',
        position: 0,
        targetSets: 1,
        targetReps: 10,
      ),
    ],
    sets: const [
      PlannedSet(exerciseId: '0001', order: 1, weightKg: 45.36, reps: 10),
    ],
  );

  testWidgets(
    'QA UX-14: al repetir, el campo y «Anterior» usan el mismo redondeo',
    (tester) async {
      final repo = FakeWorkoutsRepository(sessions: [previous]);
      final vm = _vm(repo, units: MeasurementUnits.metric, draft: repeat4536);
      addTearDown(vm.dispose);
      await vm.loadHistoryReferences();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: TrackerSetsSection(sets: vm.setItems, units: vm.units),
            ),
          ),
        ),
      );

      expect(find.text('Anterior: 45.4 kg × 10'), findsOneWidget);
      expect(find.text('45.4'), findsOneWidget);
      expect(find.text('45.36'), findsNothing);
    },
  );

  test(
    'al repetir sin tocar el peso se guarda el kg con su precisión',
    () async {
      final repo = FakeWorkoutsRepository(sessions: [previous]);
      final vm = _vm(repo, units: MeasurementUnits.metric, draft: repeat4536);
      addTearDown(vm.dispose);
      vm.toggleSetCompleted(0);

      await vm.finishSession();

      expect(
        (repo.createdPayloads.single['sets'] as List).single['weight'],
        45.36,
      );
    },
  );

  test('si se cambia el peso precargado se guarda lo escrito', () async {
    final repo = FakeWorkoutsRepository(sessions: [previous]);
    final vm = _vm(repo, units: MeasurementUnits.metric, draft: repeat4536);
    addTearDown(vm.dispose);
    vm.setWeightText(0, '47.5');
    vm.toggleSetCompleted(0);

    await vm.finishSession();

    expect(
      (repo.createdPayloads.single['sets'] as List).single['weight'],
      47.5,
    );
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
      closeTo(61.2349700, 1e-6),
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
    expect(vm.setItems.first.errorText, 'Peso: de 0 a 2,204.6 lb');
  });
}
