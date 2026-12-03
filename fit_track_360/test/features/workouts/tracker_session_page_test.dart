import 'dart:convert';

import 'package:fit_track_360/core/network/api_client.dart';
import 'package:fit_track_360/design_system/components/secondary_button.dart';
import 'package:fit_track_360/features/exercises/data/exercise.dart';
import 'package:fit_track_360/features/exercises/data/exercises_api.dart';
import 'package:fit_track_360/features/exercises/presentation/widgets/exercise_media_view.dart';
import 'package:fit_track_360/features/workouts/domain/tracker_location_provider.dart';
import 'package:fit_track_360/features/workouts/domain/workout_session_draft.dart';
import 'package:fit_track_360/features/workouts/presentation/tracker_session_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fake_workouts_repository.dart';

/// Ubicación configurable para los tres estados de P2.
class _ScriptedLocation implements TrackerLocationProvider {
  _ScriptedLocation({required this.access, required this.result});

  TrackerLocationAccess access;
  TrackerLocationResult result;
  int requests = 0;
  int appSettings = 0;
  int locationSettings = 0;

  @override
  Future<TrackerLocationAccess> checkAccess() async => access;

  @override
  Future<TrackerLocationResult> getApproximateLocation() async {
    requests++;
    return result;
  }

  @override
  Future<bool> openAppSettings() async {
    appSettings++;
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    locationSettings++;
    return true;
  }
}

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

Map<String, Object?> _exerciseJson(String id, String name) => {
  'id': id,
  'name': name,
  'bodyPart': 'waist',
  'equipment': 'body weight',
  'target': 'abs',
  'imageFile': '$id.jpg',
  'attribution': 'Gym Visual',
};

/// Catálogo con un ejercicio por id; registra las rutas pedidas.
MockClient _catalog(List<String> paths) {
  return MockClient((request) async {
    paths.add(request.url.path + (request.url.hasQuery ? '?' : ''));
    final segments = request.url.pathSegments;
    final body = segments.last == 'exercises'
        ? {
            'items': [_exerciseJson('0001', 'Crunch')],
            'total': 1,
            'page': 1,
            'pageSize': 20,
          }
        : _exerciseJson(segments.last, 'Ejercicio ${segments.last}');
    return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
  });
}

const _crunch = Exercise(
  id: '0001',
  name: 'crunch',
  nameEs: 'Abdominal corto',
  bodyPart: 'waist',
  equipment: 'body weight',
  target: 'abs',
  imageFile: '0001.jpg',
  attribution: 'Gym Visual',
);

final _routineDraft = WorkoutSessionDraft(
  routineId: 'rutina-1',
  routineName: 'Pierna',
  startedAt: DateTime.utc(2026, 11, 10, 18),
  exercises: const [
    PlannedExercise(
      exerciseId: 'ej-b',
      exerciseName: 'Zancada',
      position: 1,
      targetSets: 1,
      targetReps: 12,
    ),
    PlannedExercise(
      exerciseId: 'ej-a',
      exerciseName: 'Sentadilla',
      position: 0,
      targetSets: 2,
      targetReps: 8,
    ),
  ],
);

Finder _scrollable() => find.byWidgetPredicate(
  (widget) =>
      widget is Scrollable && widget.axisDirection == AxisDirection.down,
);

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 250, scrollable: _scrollable().first);
  await tester.pumpAndSettle();
}

Future<void> _completeFirstSet(WidgetTester tester) async {
  await _scrollTo(tester, find.text('Serie 1'));
  final toggle = find.byTooltip('Marcar serie como completada').first;
  await tester.ensureVisible(toggle);
  await tester.pumpAndSettle();
  await tester.tap(toggle);
  await tester.pumpAndSettle();
}

/// Monta el tracker sobre una pantalla base para poder volver.
Future<void> _pumpTracker(
  WidgetTester tester, {
  TrackerSessionArgs? args,
  FakeWorkoutsRepository? repository,
  List<String>? paths,
  TrackerLocationProvider? location,
}) async {
  final client = ApiClient(
    storage: FakeSessionStorage(),
    httpClient: _catalog(paths ?? []),
  );
  addTearDown(client.dispose);
  final router = GoRouter(
    initialLocation: '/app',
    routes: [
      GoRoute(
        path: '/app',
        builder: (context, state) => Scaffold(
          body: TextButton(
            onPressed: () => context.push(workoutTrackerRoute, extra: args),
            child: const Text('Inicio'),
          ),
        ),
      ),
      GoRoute(
        path: workoutTrackerRoute,
        builder: (context, state) => TrackerSessionPage(
          args: state.extra as TrackerSessionArgs?,
          workoutsRepository:
              repository ?? FakeWorkoutsRepository(sessions: const []),
          exercisesApi: ExercisesApi(client),
          locationProvider: location ?? _NoLocation(),
          apiClient: client,
        ),
      ),
      GoRoute(
        path: '/app/entrenamientos/:id',
        builder: (context, state) =>
            Text('Detalle ${state.pathParameters['id']}'),
      ),
    ],
  );
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.tap(find.text('Inicio'));
  await tester.pumpAndSettle();
}

/// Libera el tracker (y sus cronómetros) al terminar la prueba.
Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
}

void main() {
  testWidgets('sin argumentos pide elegir ejercicio y no toma el primero', (
    tester,
  ) async {
    final paths = <String>[];
    await _pumpTracker(tester, paths: paths);

    expect(find.text('Elige un ejercicio para empezar'), findsOneWidget);
    expect(find.text('Elegir ejercicio'), findsOneWidget);
    expect(find.text('Entrenamiento en curso'), findsNothing);
    expect(paths, isEmpty);
    await _unmount(tester);
  });

  testWidgets('al elegir en el selector inicia la sesión con ese ejercicio', (
    tester,
  ) async {
    await _pumpTracker(tester);

    await tester.tap(find.text('Elegir ejercicio'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crunch'));
    await tester.pumpAndSettle();

    expect(find.text('Entrenamiento en curso'), findsOneWidget);
    expect(find.text('Crunch'), findsOneWidget);
    expect(find.text('Cambiar ejercicio'), findsOneWidget);
    await _unmount(tester);
  });

  testWidgets('muestra etiquetas en español e imagen del catálogo', (
    tester,
  ) async {
    await _pumpTracker(
      tester,
      args: const TrackerSessionArgs(exercise: _crunch),
    );

    expect(find.text('Abdominal corto'), findsOneWidget);
    expect(find.text('Cintura'), findsOneWidget);
    expect(find.text('Abdominales'), findsOneWidget);
    expect(find.text('Peso corporal'), findsOneWidget);
    expect(find.text('waist'), findsNothing);
    expect(find.text('body weight'), findsNothing);
    expect(find.text('abs'), findsNothing);
    expect(find.byType(ExerciseMediaView), findsOneWidget);
    expect(find.text('Vista previa multimedia del ejercicio'), findsNothing);
    await _unmount(tester);
  });

  testWidgets('los textos del tracker llevan acentos', (tester) async {
    await _pumpTracker(
      tester,
      args: const TrackerSessionArgs(exercise: _crunch),
    );

    expect(find.text('Sesión en curso'), findsOneWidget);
    await _scrollTo(tester, find.text('Sin ubicación capturada todavía'));
    expect(find.text('Sin ubicación capturada todavía'), findsOneWidget);
    await _unmount(tester);
  });

  testWidgets('una rutina abre el tracker con todos sus ejercicios', (
    tester,
  ) async {
    final repository = FakeWorkoutsRepository(sessions: const []);
    await _pumpTracker(
      tester,
      args: TrackerSessionArgs(draft: _routineDraft),
      repository: repository,
    );

    expect(find.text('Ejercicio 1 de 2'), findsOneWidget);
    expect(find.text('Sentadilla'), findsOneWidget);
    expect(find.byType(ExerciseMediaView), findsOneWidget);

    await _completeFirstSet(tester);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Siguiente'),
      -250,
      scrollable: _scrollable().first,
    );
    await tester.ensureVisible(find.text('Siguiente'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Siguiente'));
    await tester.pumpAndSettle();
    expect(find.text('Ejercicio 2 de 2'), findsOneWidget);
    expect(find.text('Zancada'), findsOneWidget);
    await _completeFirstSet(tester);
    await tester.pumpAndSettle();

    await _scrollTo(tester, find.text('Finalizar entrenamiento'));
    await tester.tap(find.text('Finalizar entrenamiento'));
    await tester.pumpAndSettle();

    // Sentadilla tenía 2 series y solo se completó una: se avisa.
    expect(find.text('¿Finalizar el entrenamiento?'), findsOneWidget);
    expect(
      find.text(
        'Se descartará 1 serie no completada. Solo se guardan las series '
        'que marcaste como completadas.',
      ),
      findsOneWidget,
    );
    expect(repository.createdPayloads, isEmpty);
    await tester.tap(find.text('Finalizar'));
    await tester.pumpAndSettle();

    final payload = repository.createdPayloads.single;
    expect(payload['routineId'], 'rutina-1');
    expect(payload['endedAt'], isNotNull);
    expect(payload['sets'], [
      {'exerciseId': 'ej-a', 'order': 1, 'weight': 0.0, 'reps': 8},
      {'exerciseId': 'ej-b', 'order': 2, 'weight': 0.0, 'reps': 12},
    ]);
    expect(find.text('Detalle created-1'), findsOneWidget);
  });

  testWidgets('cancelar el aviso de series pendientes no guarda', (
    tester,
  ) async {
    final repository = FakeWorkoutsRepository(sessions: const []);
    await _pumpTracker(
      tester,
      args: TrackerSessionArgs(draft: _routineDraft),
      repository: repository,
    );
    await _completeFirstSet(tester);

    await _scrollTo(tester, find.text('Finalizar entrenamiento'));
    await tester.tap(find.text('Finalizar entrenamiento'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Se descartarán 2 series no completadas. Solo se guardan las series '
        'que marcaste como completadas.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Seguir entrenando'));
    await tester.pumpAndSettle();

    expect(repository.createdPayloads, isEmpty);
    expect(find.text('Entrenamiento en curso'), findsOneWidget);
    await _unmount(tester);
  });

  group('salir con una sesión activa', () {
    testWidgets('el botón Volver pide confirmación', (tester) async {
      await _pumpTracker(
        tester,
        args: const TrackerSessionArgs(exercise: _crunch),
      );

      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(find.text('¿Descartar la sesión?'), findsOneWidget);

      await tester.tap(find.text('Seguir entrenando'));
      await tester.pumpAndSettle();
      expect(find.text('Entrenamiento en curso'), findsOneWidget);

      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Descartar sesión'));
      await tester.pumpAndSettle();
      expect(find.text('Inicio'), findsOneWidget);
      await _unmount(tester);
    });

    testWidgets('el gesto de volver del sistema también pregunta', (
      tester,
    ) async {
      await _pumpTracker(
        tester,
        args: const TrackerSessionArgs(exercise: _crunch),
      );

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('¿Descartar la sesión?'), findsOneWidget);
      expect(find.text('Entrenamiento en curso'), findsOneWidget);
      await _unmount(tester);
    });

    testWidgets(
      'iOS: el gesto de borde pregunta en lugar de bloquearse',
      (tester) async {
        await _pumpTracker(
          tester,
          args: const TrackerSessionArgs(exercise: _crunch),
        );

        await tester.dragFrom(const Offset(5, 300), const Offset(500, 0));
        await tester.pumpAndSettle();

        expect(find.text('¿Descartar la sesión?'), findsOneWidget);
        expect(find.text('Entrenamiento en curso'), findsOneWidget);
        await _unmount(tester);
      },
      variant: const TargetPlatformVariant(<TargetPlatform>{
        TargetPlatform.iOS,
      }),
    );

    testWidgets('sin sesión iniciada sale sin preguntar', (tester) async {
      await _pumpTracker(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('¿Descartar la sesión?'), findsNothing);
      expect(find.text('Inicio'), findsOneWidget);
    });
  });

  group('P2 ubicación: pantalla previa, tres estados y GPS apagado', () {
    void pressButton(WidgetTester tester, Finder label) {
      final button = tester.widget<SecondaryButton>(
        find.ancestor(of: label, matching: find.byType(SecondaryButton)),
      );
      button.onPressed!();
    }

    Future<void> tapUseLocation(WidgetTester tester) async {
      // Pantalla alta: el aviso y sus botones caben sin quedar bajo la barra.
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final button = find.text('Usar ubicación actual');
      await _scrollTo(tester, button);
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    testWidgets('concedido: pantalla previa y luego la ubicación aproximada', (
      tester,
    ) async {
      final location = _ScriptedLocation(
        access: TrackerLocationAccess.needsPrompt,
        result: const TrackerLocationResult.found(
          TrackerGpsFix(latitude: 18.85, longitude: -99.2),
        ),
      );
      await _pumpTracker(
        tester,
        args: const TrackerSessionArgs(exercise: _crunch),
        location: location,
      );
      await tapUseLocation(tester);

      expect(find.text('¿Usar tu ubicación?'), findsOneWidget);
      expect(location.requests, 0);
      await tester.tap(find.byKey(const Key('permission-rationale-continue')));
      await tester.pumpAndSettle();

      expect(location.requests, 1);
      expect(
        find.text('Ubicación aproximada: 18.8500, -99.2000'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('tracker-clear-gps')), findsOneWidget);
      await _unmount(tester);
    });

    testWidgets('«Ahora no» no pide la ubicación', (tester) async {
      final location = _ScriptedLocation(
        access: TrackerLocationAccess.needsPrompt,
        result: const TrackerLocationResult.failed(TrackerLocationIssue.denied),
      );
      await _pumpTracker(
        tester,
        args: const TrackerSessionArgs(exercise: _crunch),
        location: location,
      );
      await tapUseLocation(tester);
      await tester.tap(find.byKey(const Key('permission-rationale-cancel')));
      await tester.pumpAndSettle();

      expect(location.requests, 0);
      expect(find.byKey(const Key('tracker-location-notice')), findsNothing);
      await _unmount(tester);
    });

    testWidgets('denegado: aviso con zona manual y «Reintentar»', (
      tester,
    ) async {
      final location = _ScriptedLocation(
        access: TrackerLocationAccess.needsPrompt,
        result: const TrackerLocationResult.failed(TrackerLocationIssue.denied),
      );
      await _pumpTracker(
        tester,
        args: const TrackerSessionArgs(exercise: _crunch),
        location: location,
      );
      await tapUseLocation(tester);
      await tester.tap(find.byKey(const Key('permission-rationale-continue')));
      await tester.pumpAndSettle();

      expect(find.text('Permiso de ubicación denegado'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
      expect(find.text('Abrir ajustes'), findsNothing);

      final manual = find.text('Escribir la zona');
      await tester.ensureVisible(manual);
      await tester.tap(manual);
      await tester.pumpAndSettle();
      expect(find.text('Ej. Gimnasio Norte'), findsOneWidget);
      await _unmount(tester);
    });

    testWidgets(
      'denegado para siempre: sin pantalla previa y «Abrir ajustes»',
      (tester) async {
        final location = _ScriptedLocation(
          access: TrackerLocationAccess.permanentlyDenied,
          result: const TrackerLocationResult.failed(
            TrackerLocationIssue.permanentlyDenied,
          ),
        );
        await _pumpTracker(
          tester,
          args: const TrackerSessionArgs(exercise: _crunch),
          location: location,
        );
        await tapUseLocation(tester);

        expect(find.text('¿Usar tu ubicación?'), findsNothing);
        expect(
          find.textContaining('El sistema ya no pregunta'),
          findsOneWidget,
        );
        final settings = find.text('Abrir ajustes');
        pressButton(tester, settings);
        await tester.pumpAndSettle();
        expect(location.appSettings, 1);
        await _unmount(tester);
      },
    );

    testWidgets('GPS apagado: lo informa y ofrece «Activar ubicación»', (
      tester,
    ) async {
      final location = _ScriptedLocation(
        access: TrackerLocationAccess.serviceDisabled,
        result: const TrackerLocationResult.failed(
          TrackerLocationIssue.serviceDisabled,
        ),
      );
      await _pumpTracker(
        tester,
        args: const TrackerSessionArgs(exercise: _crunch),
        location: location,
      );
      await tapUseLocation(tester);

      expect(find.text('Ubicación apagada'), findsOneWidget);
      final activate = find.text('Activar ubicación');
      // La barra fija de «Finalizar» tapa el final del aviso en la prueba;
      // se invoca la acción del botón directamente.
      pressButton(tester, activate);
      await tester.pumpAndSettle();
      expect(location.locationSettings, 1);
      await _unmount(tester);
    });
  });
}
