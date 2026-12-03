import 'package:fit_track_360/core/units/measurement_units.dart';
import 'package:fit_track_360/features/workouts/data/workout_session.dart';
import 'package:fit_track_360/features/workouts/data/workouts_api.dart';
import 'package:fit_track_360/features/workouts/domain/tracker_location_provider.dart';
import 'package:fit_track_360/features/workouts/domain/workout_limits.dart';
import 'package:fit_track_360/features/workouts/domain/workout_session_draft.dart';
import 'package:fit_track_360/features/workouts/presentation/session_editor_view_model.dart';
import 'package:fit_track_360/features/workouts/presentation/tracker_page.dart';
import 'package:fit_track_360/features/workouts/presentation/tracker_view_model.dart';
import 'package:fit_track_360/features/workouts/presentation/workout_form_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fake_workouts_repository.dart';

// AUD-08 (#268): la app no deja enviar valores que el API rechaza con 400.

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

class _RecordingApi implements WorkoutsApi {
  final created = <WorkoutSessionDraft>[];

  @override
  Future<WorkoutSession> create(WorkoutSessionDraft draft) async {
    created.add(draft);
    return fakeSession();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

final _draft = WorkoutSessionDraft(
  startedAt: DateTime.utc(2026, 11, 12),
  exercises: const [
    PlannedExercise(
      exerciseId: '0001',
      exerciseName: 'Sentadilla',
      position: 0,
      targetSets: 1,
      targetReps: 5,
    ),
  ],
  sets: const [PlannedSet(exerciseId: '0001', order: 1, weightKg: 0, reps: 5)],
);

TrackerViewModel _tracker(
  FakeWorkoutsRepository repo, {
  MeasurementUnits units = MeasurementUnits.metric,
}) {
  final vm = TrackerViewModel.plan(
    repository: repo,
    locationProvider: _NoLocation(),
    exercises: TrackerExercisePlan.listFromDraft(_draft),
    autoStartSessionTimer: false,
    now: () => DateTime.utc(2026, 11, 12, 12),
    units: units,
  );
  addTearDown(vm.dispose);
  return vm;
}

void main() {
  group('WorkoutLimits', () {
    test('coincide con las cotas del API', () {
      expect(WorkoutLimits.maxWeightKg, 1000);
      expect(WorkoutLimits.maxReps, 1000);
      expect(WorkoutLimits.maxSets, 10000);
      expect(WorkoutLimits.maxNotesLength, 1000);
      expect(WorkoutLimits.maxLocationLength, 120);
      expect(TrackerViewModel.maxWeightKg, WorkoutLimits.maxWeightKg);
      expect(TrackerViewModel.maxReps, WorkoutLimits.maxReps);
      expect(SessionEditorViewModel.maxWeightKg, WorkoutLimits.maxWeightKg);
      expect(SessionEditorViewModel.maxReps, WorkoutLimits.maxReps);
    });

    test('las notas aceptan hasta 1000 caracteres sin contar espacios', () {
      expect(WorkoutLimits.notesError('n' * 1000), isNull);
      expect(WorkoutLimits.notesError('  ${'n' * 1000}  '), isNull);
      expect(
        WorkoutLimits.notesError('n' * 1001),
        'Las notas pueden tener hasta 1,000 caracteres.',
      );
    });

    test('cuenta puntos de código como el API, no lo que se ve', () {
      // Familia con ZWJ: un carácter visible, 7 puntos de código.
      const family = '👨‍👩‍👧‍👦';
      expect(family.runes.length, 7);
      expect(WorkoutLimits.notesError(family * 142), isNull);
      expect(WorkoutLimits.notesError(family * 143), isNotNull);
    });
  });

  group('series por sesión (maxSets)', () {
    test('permite 10000 series y rechaza la 10001', () {
      final vm = SessionEditorViewModel();
      addTearDown(vm.dispose);
      vm.addExercise(exerciseId: '0001', name: 'Sentadilla');
      for (var i = 1; i < WorkoutLimits.maxSets; i++) {
        vm.addSet(0);
      }

      expect(vm.totalSets, WorkoutLimits.maxSets);
      expect(vm.isValid, isTrue);
      expect(vm.setsError, isNull);

      vm.addSet(0);
      expect(vm.totalSets, WorkoutLimits.maxSets);
      expect(vm.setsError, WorkoutLimits.maxSetsError);

      vm.addExercise(exerciseId: '0002', name: 'Press de banca');
      expect(vm.blocks, hasLength(1));
      expect(vm.totalSets, WorkoutLimits.maxSets);

      vm.removeSet(0, 0);
      expect(vm.setsError, isNull);
      vm.addSet(0);
      expect(vm.totalSets, WorkoutLimits.maxSets);
      expect(vm.setsError, isNull);
    });
  });

  group('peso en lb convertido a kg', () {
    // El kg exacto depende de si la conversión redondea a 2 decimales
    // (2204.62 lb → 1000 kg) o no (→ 999.9988 kg, desde UX-14): las pruebas
    // comprueban la cota (≤ 1000) y la cercanía, nunca la igualdad exacta.
    final atMostMax = lessThanOrEqualTo(WorkoutLimits.maxWeightKg);
    final nearMax = closeTo(WorkoutLimits.maxWeightKg, 0.01);

    test('todo peso aceptado en lb se envía dentro de 1000 kg', () {
      final vm = SessionEditorViewModel(initial: _draft, units: _pounds);
      addTearDown(vm.dispose);
      for (var cents = 220400; cents <= 220500; cents++) {
        final text = (cents / 100).toStringAsFixed(2);
        vm.setWeight(0, 0, text);
        if (vm.weightError(0, 0) == null) {
          expect(vm.sets.single.weightKg, atMostMax, reason: '$text lb');
        }
      }
      vm.setWeight(0, 0, '2204.62');
      expect(vm.weightError(0, 0), isNull);
      expect(vm.sets.single.weightKg, allOf(atMostMax, nearMax));
      vm.setWeight(0, 0, '2204.64');
      expect(vm.weightError(0, 0), 'De 0 a 2,204.6 lb');
    });

    test('el máximo que anuncia el mensaje en lb se acepta (H-09)', () {
      final vm = SessionEditorViewModel(initial: _draft, units: _pounds);
      addTearDown(vm.dispose);
      // Todo valor hasta el anunciado (2204.6), en pasos de 0.01 lb.
      for (var cents = 220000; cents <= 220460; cents++) {
        final text = (cents / 100).toStringAsFixed(2);
        vm.setWeight(0, 0, text);
        expect(vm.weightError(0, 0), isNull, reason: '$text lb');
        expect(vm.sets.single.weightKg, atMostMax, reason: '$text lb');
      }
      vm.setWeight(0, 0, '2204.6');
      expect(vm.weightError(0, 0), isNull);
      vm.setWeight(0, 0, '2205');
      expect(vm.weightError(0, 0), 'De 0 a 2,204.6 lb');

      final tracker = _tracker(
        FakeWorkoutsRepository(sessions: const []),
        units: _pounds,
      );
      tracker.setWeightText(0, '2204.6');
      expect(tracker.setItems.single.hasWeightError, isFalse);
      tracker.setWeightText(0, '2205');
      expect(tracker.setItems.single.errorText, 'Peso: de 0 a 2,204.6 lb');
    });

    test('en kg el máximo anunciado es 1000 sin decimales', () {
      final vm = SessionEditorViewModel(
        initial: _draft,
        units: MeasurementUnits.metric,
      );
      addTearDown(vm.dispose);
      vm.setWeight(0, 0, '1000');
      expect(vm.weightError(0, 0), isNull);
      vm.setWeight(0, 0, '1000.01');
      expect(vm.weightError(0, 0), 'De 0 a 1,000 kg');
    });

    test(
      'el tracker no envía más de 1000 kg aunque se capture en lb',
      () async {
        final repo = FakeWorkoutsRepository(sessions: const []);
        final vm = _tracker(repo, units: _pounds);
        // Fuera de rango no se puede completar la serie.
        vm.setWeightText(0, '2204.64');
        vm.toggleSetCompleted(0);
        expect(vm.setItems.single.errorText, 'Peso: de 0 a 2,204.6 lb');
        vm.setWeightText(0, '2204.62');
        vm.toggleSetCompleted(0);
        // Una serie ya completada que se edita fuera de rango no se envía.
        vm.setWeightText(0, '2204.64');

        expect(await vm.finishSession(), isNull);
        expect(repo.createdPayloads, isEmpty);
        expect(vm.setItems.single.errorText, 'Peso: de 0 a 2,204.6 lb');

        vm.setWeightText(0, '2204.62');
        expect(await vm.finishSession(), isNotNull);
        final sent = (repo.createdPayloads.single['sets'] as List).single;
        expect(sent['weight'], allOf(atMostMax, nearMax));
      },
    );
  });

  group('repeticiones', () {
    test('el tracker acepta 1000 y marca 1001 en el campo', () {
      final vm = _tracker(FakeWorkoutsRepository(sessions: const []));
      vm.setRepsText(0, '1000');
      expect(vm.setItems.single.hasRepsError, isFalse);
      vm.setRepsText(0, '1001');
      expect(vm.setItems.single.hasRepsError, isTrue);
      expect(vm.setItems.single.errorText, 'Repeticiones: entero de 1 a 1,000');
    });
  });

  group('notas', () {
    test('el tracker no finaliza con notas demasiado largas', () async {
      final repo = FakeWorkoutsRepository(sessions: const []);
      final vm = _tracker(repo);
      vm.toggleSetCompleted(0);
      vm.updateNotes('n' * 1001);

      expect(vm.notesError, WorkoutLimits.notesTooLongError);
      expect(await vm.finishSession(), isNull);
      expect(vm.finishError, WorkoutLimits.notesTooLongError);
      expect(repo.createdPayloads, isEmpty);

      vm.updateNotes('n' * 1000);
      expect(vm.notesError, isNull);
      expect(await vm.finishSession(), isNotNull);
      expect(repo.createdPayloads.single['notes'], 'n' * 1000);
    });

    test('el registro manual marca las notas y no guarda', () async {
      final api = _RecordingApi();
      final vm = WorkoutFormViewModel(
        api: api,
        draft: _draft,
        now: () => DateTime(2026, 11, 20, 7, 30),
      );
      addTearDown(vm.dispose);
      vm.setStartedAt(DateTime(2026, 11, 20, 5));
      vm.setNotes('n' * 1001);

      expect(vm.notesError, WorkoutLimits.notesTooLongError);
      expect(await vm.save(), WorkoutFormSaveResult.invalid);
      expect(api.created, isEmpty);

      vm.setNotes('n' * 1000);
      expect(vm.notesError, isNull);
      expect(await vm.save(), WorkoutFormSaveResult.saved);
      expect(api.created, hasLength(1));
    });

    testWidgets('el campo de notas del tracker limita y muestra su error', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: TrackerPage(notesError: WorkoutLimits.notesTooLongError),
        ),
      );
      final field = find.byKey(const Key('tracker-notes'));
      await tester.scrollUntilVisible(
        field,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        tester.widget<TextField>(field).maxLength,
        WorkoutLimits.maxNotesLength,
      );
      expect(find.text(WorkoutLimits.notesTooLongError), findsOneWidget);
      // QA-16: el contador lleva separador de miles, como el resto de la app.
      expect(find.text('0/1,000'), findsOneWidget);
      expect(find.text('0/1000'), findsNothing);
    });
  });
}
