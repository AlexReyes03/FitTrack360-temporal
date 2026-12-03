import 'package:fit_track_360/features/routines/domain/routine.dart';
import 'package:fit_track_360/features/routines/domain/start_session_from_routine.dart';
import 'package:fit_track_360/design_system/components/primary_button.dart';
import 'package:fit_track_360/features/routines/presentation/start_session_button.dart';
import 'package:fit_track_360/features/workouts/domain/workout_session_draft.dart';
import 'package:fit_track_360/features/workouts/presentation/tracker_session_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

const _fullRoutine = Routine(
  id: 'rutina-1',
  name: 'Pierna',
  exercises: [
    RoutineExercise(
      exerciseId: 'ej-b',
      exerciseName: 'Zancada',
      position: 1,
      targetSets: 3,
      targetReps: 12,
    ),
    RoutineExercise(
      exerciseId: 'ej-a',
      exerciseName: 'Sentadilla',
      position: 0,
      targetSets: 4,
      targetReps: 8,
    ),
  ],
);

const _emptyRoutine = Routine(id: 'rutina-2', name: 'Vacía', exercises: []);

const _emptyMessage = emptyRoutineMessage;

Future<WorkoutSessionDraft?> _tapWithRouter(
  WidgetTester tester,
  Routine routine,
) async {
  WorkoutSessionDraft? received;
  final router = GoRouter(
    initialLocation: '/rutina',
    routes: [
      GoRoute(
        path: '/rutina',
        builder: (context, state) =>
            Scaffold(body: StartSessionButton(routine: routine)),
      ),
      GoRoute(
        path: '/app/tracker',
        builder: (context, state) {
          received = (state.extra as TrackerSessionArgs?)?.draft;
          return const Scaffold(body: Text('Pantalla de sesión'));
        },
      ),
    ],
  );
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.tap(find.text('Iniciar entrenamiento'));
  await tester.pumpAndSettle();
  return received;
}

void main() {
  testWidgets('abre el tracker con el borrador de la rutina', (tester) async {
    final draft = await _tapWithRouter(tester, _fullRoutine);

    expect(find.text('Pantalla de sesión'), findsOneWidget);
    expect(draft, isNotNull);
    expect(draft!.routineId, 'rutina-1');
    expect(draft.exercises.map((e) => e.exerciseName), [
      'Sentadilla',
      'Zancada',
    ]);
  });

  testWidgets('con rutina vacía muestra el error y no navega', (tester) async {
    final draft = await _tapWithRouter(tester, _emptyRoutine);

    expect(draft, isNull);
    expect(find.text('Pantalla de sesión'), findsNothing);
    expect(find.text(_emptyMessage), findsOneWidget);
  });

  testWidgets(
    'QA-13 H-10: con rutina vacía el botón ya está deshabilitado y explica '
    'el motivo sin pedir editar la rutina',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StartSessionButton(routine: _emptyRoutine, onStarted: (_) {}),
          ),
        ),
      );

      final button = tester.widget<PrimaryButton>(find.byType(PrimaryButton));
      expect(button.onPressed, isNull);
      expect(find.text(_emptyMessage), findsOneWidget);
      expect(find.textContaining('Agrega'), findsNothing);
    },
  );

  testWidgets('acepta un onStarted propio para reutilizarse', (tester) async {
    WorkoutSessionDraft? received;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StartSessionButton(
            routine: _fullRoutine,
            onStarted: (draft) => received = draft,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Iniciar entrenamiento'));
    await tester.pump();

    expect(received?.exercises.first.targetSets, 4);
    expect(find.text(_emptyMessage), findsNothing);
  });

  testWidgets('limpia el error al cambiar a una rutina con ejercicios', (
    tester,
  ) async {
    Widget host(Routine routine) => MaterialApp(
      home: Scaffold(
        body: StartSessionButton(routine: routine, onStarted: (_) {}),
      ),
    );

    await tester.pumpWidget(host(_emptyRoutine));
    await tester.tap(find.text('Iniciar entrenamiento'));
    await tester.pump();
    expect(find.text(_emptyMessage), findsOneWidget);

    await tester.pumpWidget(host(_fullRoutine));
    await tester.pump();

    expect(find.text(_emptyMessage), findsNothing);
  });

  testWidgets('conserva el error si la nueva rutina sigue vacía', (
    tester,
  ) async {
    Widget host(Routine routine) => MaterialApp(
      home: Scaffold(
        body: StartSessionButton(routine: routine, onStarted: (_) {}),
      ),
    );

    await tester.pumpWidget(host(_emptyRoutine));
    await tester.tap(find.text('Iniciar entrenamiento'));
    await tester.pump();

    await tester.pumpWidget(
      host(const Routine(id: 'rutina-3', name: 'Otra vacía', exercises: [])),
    );
    await tester.pump();

    expect(find.text(_emptyMessage), findsOneWidget);
  });
}
