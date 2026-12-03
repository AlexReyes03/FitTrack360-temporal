import 'dart:convert';

import 'package:fit_track_360/core/contacts/contact_messaging.dart';
import 'package:fit_track_360/core/network/api_client.dart';
import 'package:fit_track_360/design_system/components/glass_dialog.dart';
import 'package:fit_track_360/design_system/components/primary_button.dart';
import 'package:fit_track_360/design_system/tokens/app_colors.dart';
import 'package:fit_track_360/features/auth/data/auth_api.dart';
import 'package:fit_track_360/features/workouts/data/workout_page.dart';
import 'package:fit_track_360/features/workouts/data/workout_session.dart';
import 'package:fit_track_360/features/workouts/data/workouts_api.dart';
import 'package:fit_track_360/features/workouts/data/workouts_repository_impl.dart';
import 'package:fit_track_360/features/workouts/domain/workout_not_found_exception.dart';
import 'package:fit_track_360/features/workouts/domain/workout_session_draft.dart';
import 'package:fit_track_360/features/workouts/domain/workout_set.dart';
import 'package:fit_track_360/features/workouts/domain/workout_summary_sharer.dart';
import 'package:fit_track_360/features/workouts/presentation/workout_detail_page.dart';
import 'package:fit_track_360/features/workouts/presentation/workout_detail_view_model.dart';
import 'package:fit_track_360/features/workouts/presentation/tracker_session_page.dart';
import 'package:fit_track_360/design_system/components/secondary_button.dart';
import 'package:fit_track_360/features/workouts/presentation/workout_form_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fake_workouts_repository.dart';

Future<void> _pump(
  WidgetTester tester,
  FakeWorkoutsRepository repository, {
  WorkoutSummarySharer? sharer,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: WorkoutDetailPage(
        sessionId: 'actual',
        repository: repository,
        sharer: sharer,
      ),
    ),
  );
}

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 300);
  await tester.pumpAndSettle();
}

class _Picker implements ContactPicker {
  @override
  Future<PickedContact?> pickPhone() async =>
      const PickedContact(phone: '7771234567', name: 'Luis');
}

class _Launcher implements MessageLauncher {
  final texts = <String>[];

  @override
  Future<bool> open({
    required MessageChannel channel,
    required String phone,
    required String text,
  }) async {
    texts.add(text);
    return true;
  }
}

void main() {
  testWidgets('O7: «Enviar a un contacto» manda el resumen de la sesión', (
    tester,
  ) async {
    final launcher = _Launcher();
    final repository = FakeWorkoutsRepository(sessions: [repeatableSession()]);
    await tester.pumpWidget(
      MaterialApp(
        home: WorkoutDetailPage(
          sessionId: 'actual',
          repository: repository,
          contactPicker: _Picker(),
          messageLauncher: launcher,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('workout-send-contact')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Elegir de mis contactos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('WhatsApp'));
    await tester.pumpAndSettle();

    expect(launcher.texts, hasLength(1));
    expect(launcher.texts.single, isNotEmpty);
  });

  testWidgets('edita una sesión y envía las series existentes', (tester) async {
    final api = _RecordingWorkoutsApi();
    await tester.pumpWidget(
      MaterialApp(
        home: WorkoutFormPage(api: api, editingSession: repeatableSession()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Guardar cambios'),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('workout-form-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.drag(
      find.byKey(const Key('workout-form-scroll')),
      const Offset(0, -120),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();
    expect(api.updates.single['sets'], [
      {'exerciseId': 'ej-a', 'order': 1, 'weight': 100.0, 'reps': 5},
      {'exerciseId': 'ej-a', 'order': 2, 'weight': 110.0, 'reps': 3},
      {'exerciseId': 'ej-b', 'order': 3, 'weight': 60.0, 'reps': 10},
    ]);
  });

  group('eliminar desde el detalle (QA-01)', () {
    Future<FakeWorkoutsRepository> openDetail(
      WidgetTester tester, {
      Object? deleteError,
    }) async {
      final repository = FakeWorkoutsRepository(
        sessions: [repeatableSession()],
        deleteError: deleteError,
      );
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => Scaffold(
              body: TextButton(
                onPressed: () => context.push('/detalle'),
                child: const Text('Abrir'),
              ),
            ),
          ),
          GoRoute(
            path: '/detalle',
            builder: (_, _) => WorkoutDetailPage(
              sessionId: 'actual',
              repository: repository,
              api: _RecordingWorkoutsApi(),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      return repository;
    }

    testWidgets('«Eliminar sesión» se ve sin desplazar la pantalla', (
      tester,
    ) async {
      await openDetail(tester);

      expect(find.text('Eliminar sesión').hitTestable(), findsOneWidget);
    });

    testWidgets('pide confirmación glass destructiva antes de eliminar', (
      tester,
    ) async {
      final repository = await openDetail(tester);

      await tester.tap(find.text('Eliminar sesión'));
      await tester.pumpAndSettle();

      expect(repository.deletedIds, isEmpty);
      expect(find.byType(GlassDialog), findsOneWidget);
      expect(find.text('¿Eliminar esta sesión?'), findsOneWidget);
      final confirm = tester.widget<PrimaryButton>(
        find.widgetWithText(PrimaryButton, 'Eliminar'),
      );
      expect(confirm.variant, PrimaryButtonVariant.destructive);

      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();

      expect(repository.deletedIds, ['actual']);
      expect(find.text('Abrir'), findsOneWidget);
    });

    testWidgets('cancelar no elimina', (tester) async {
      final repository = await openDetail(tester);

      await tester.tap(find.text('Eliminar sesión'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(repository.deletedIds, isEmpty);
      expect(find.text('Sesión'), findsOneWidget);
    });

    testWidgets('si falla muestra el error y se queda en el detalle', (
      tester,
    ) async {
      await openDetail(tester, deleteError: StateError('red'));

      await tester.tap(find.text('Eliminar sesión'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();

      expect(find.text(workoutDeleteFailedMessage), findsOneWidget);
      expect(find.text('Sesión'), findsOneWidget);
    });
  });

  group('zona del entrenamiento (QA-01)', () {
    testWidgets('muestra la zona manual capturada', (tester) async {
      await _pump(
        tester,
        FakeWorkoutsRepository(
          sessions: [fakeSession(location: 'Parque La Mexicana')],
        ),
      );
      await tester.pumpAndSettle();

      await _scrollTo(tester, find.text('Parque La Mexicana'));
      expect(find.text('Ubicación'), findsOneWidget);
      expect(find.text('Parque La Mexicana'), findsOneWidget);
    });

    testWidgets('sin zona no muestra la sección', (tester) async {
      await _pump(tester, FakeWorkoutsRepository(sessions: [fakeSession()]));
      await tester.pumpAndSettle();

      await _scrollTo(tester, find.text('Notas'));
      expect(find.text('Ubicación'), findsNothing);
    });
  });

  testWidgets('muestra duración, volumen, series, ejercicios y notas', (
    tester,
  ) async {
    await _pump(tester, FakeWorkoutsRepository(sessions: [fakeSession()]));
    await tester.pumpAndSettle();

    expect(find.text('Duración'), findsOneWidget);
    expect(find.text('1 h'), findsOneWidget);
    expect(find.text('Volumen'), findsOneWidget);
    expect(find.text('1,600 kg'), findsOneWidget);
    expect(find.text('Series'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('Sentadilla · 2 series'), findsOneWidget);
    expect(find.text('Press banca · 1 serie'), findsOneWidget);
    expect(find.text('Buen progreso en sentadilla'), findsOneWidget);
  });

  testWidgets('valores y títulos usan el color de texto principal', (
    tester,
  ) async {
    await _pump(tester, FakeWorkoutsRepository(sessions: [fakeSession()]));
    await tester.pumpAndSettle();

    // Regresión: se usaba el estilo de botón (texto oscuro sobre acento) y no
    // se leía sobre el fondo oscuro.
    for (final label in ['1 h', '1,600 kg', 'Ejercicios', 'Notas']) {
      final text = tester.widget<Text>(find.text(label));
      expect(text.style?.color, AppColors.textPrimary, reason: label);
    }
  });

  testWidgets('muestra la comparación cuando hay una sesión anterior', (
    tester,
  ) async {
    final previous = fakeSession(
      id: 'anterior',
      startedAt: detailStart.subtract(const Duration(days: 2)),
      duration: const Duration(minutes: 45),
      sets: const [
        WorkoutSet(exerciseName: 'Sentadilla', weightKg: 90, reps: 5),
      ],
    );
    await _pump(
      tester,
      FakeWorkoutsRepository(sessions: [fakeSession(), previous]),
    );
    await tester.pumpAndSettle();

    await _scrollTo(tester, find.text('Comparación con la sesión anterior'));
    expect(find.text('Comparación con la sesión anterior'), findsOneWidget);
    await _scrollTo(tester, find.text('+2'));
    expect(find.text('+15 min'), findsOneWidget);
    expect(find.text('+1,150 kg'), findsOneWidget);
    expect(find.text('+2'), findsOneWidget);
  });

  testWidgets('sin sesión previa muestra el aviso y no bloquea el resumen', (
    tester,
  ) async {
    await _pump(tester, FakeWorkoutsRepository(sessions: [fakeSession()]));
    await tester.pumpAndSettle();

    expect(find.text('1,600 kg'), findsOneWidget);
    await _scrollTo(
      tester,
      find.text('Aún no hay una sesión anterior para comparar.'),
    );
    expect(
      find.text('Aún no hay una sesión anterior para comparar.'),
      findsOneWidget,
    );
  });

  testWidgets('sesión sin fin ni series muestra estados claros', (
    tester,
  ) async {
    await _pump(
      tester,
      FakeWorkoutsRepository(
        sessions: [fakeSession(duration: null, notes: null, sets: const [])],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sin registrar'), findsOneWidget);
    expect(find.text('0 kg'), findsOneWidget);
    expect(find.text('Sin ejercicios registrados'), findsOneWidget);
    expect(find.text('Sin notas'), findsOneWidget);
  });

  testWidgets('error al cargar muestra el mensaje y reintentar', (
    tester,
  ) async {
    await _pump(
      tester,
      FakeWorkoutsRepository(
        sessions: const [],
        getError: const AuthApiException('No se pudo conectar'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No se pudo conectar'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
    expect(find.text('Duración'), findsNothing);
  });

  testWidgets('carga la sesión por id desde el API real con MockClient', (
    tester,
  ) async {
    final requested = <String>[];
    final client = MockClient((request) async {
      requested.add(request.url.path);
      final body = request.url.path.endsWith('/actual')
          ? _sessionJson()
          : [_sessionJson()];
      return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
    });
    final repository = ApiWorkoutsRepository(
      WorkoutsApi(ApiClient(storage: FakeSessionStorage(), httpClient: client)),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: WorkoutDetailPage(sessionId: 'actual', repository: repository),
      ),
    );
    await tester.pumpAndSettle();

    expect(requested, contains('/api/v1/workouts/actual'));
    expect(find.text('1 h 15 min'), findsOneWidget);
    expect(find.text('Sin ejercicios registrados'), findsOneWidget);
  });

  group('compartir', () {
    testWidgets('envía el resumen sin notas al pulsar Compartir', (
      tester,
    ) async {
      final sharer = FakeWorkoutSummarySharer();
      await _pump(
        tester,
        FakeWorkoutsRepository(sessions: [fakeSession()]),
        sharer: sharer,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Compartir'));
      await tester.pumpAndSettle();

      final call = sharer.calls.single;
      expect(call.text, contains('Volumen: 1,600 kg'));
      expect(call.text, isNot(contains('Buen progreso')));
      expect(call.origin, isNotNull);
    });

    testWidgets('cancelar la hoja no muestra error', (tester) async {
      final sharer = FakeWorkoutSummarySharer(
        result: WorkoutShareResult.dismissed,
      );
      await _pump(
        tester,
        FakeWorkoutsRepository(sessions: [fakeSession()]),
        sharer: sharer,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Compartir'));
      await tester.pumpAndSettle();

      expect(find.text(workoutShareFailedMessage), findsNothing);
      expect(find.text('Compartir'), findsOneWidget);
    });

    testWidgets('un error muestra un mensaje neutro', (tester) async {
      final sharer = FakeWorkoutSummarySharer(error: StateError('interno'));
      await _pump(
        tester,
        FakeWorkoutsRepository(sessions: [fakeSession()]),
        sharer: sharer,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Compartir'));
      await tester.pumpAndSettle();

      expect(find.text(workoutShareFailedMessage), findsOneWidget);
      expect(find.textContaining('interno'), findsNothing);
    });

    testWidgets(
      'no permite compartir dos veces mientras la hoja está abierta',
      (tester) async {
        final sharer = GatedWorkoutSummarySharer();
        await _pump(
          tester,
          FakeWorkoutsRepository(sessions: [fakeSession()]),
          sharer: sharer,
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Compartir'));
        await tester.pump();
        expect(find.text('Compartiendo…'), findsOneWidget);

        await tester.tap(find.text('Compartiendo…'));
        await tester.pump();
        expect(sharer.calls, 1);

        sharer.gate.complete(WorkoutShareResult.shared);
        await tester.pumpAndSettle();
        expect(find.text('Compartir'), findsOneWidget);
      },
    );
  });

  group('repetir entrenamiento', () {
    testWidgets('abre el tracker con el borrador y no crea la sesión', (
      tester,
    ) async {
      final api = _RecordingWorkoutsApi();
      TrackerSessionArgs? received;
      final router = GoRouter(
        initialLocation: '/app/entrenamientos/actual',
        routes: [
          GoRoute(
            path: '/app/entrenamientos/:id',
            builder: (context, state) => WorkoutDetailPage(
              sessionId: state.pathParameters['id']!,
              repository: FakeWorkoutsRepository(
                sessions: [repeatableSession()],
              ),
              api: api,
            ),
          ),
          GoRoute(
            path: workoutTrackerRoute,
            builder: (context, state) {
              received = state.extra as TrackerSessionArgs?;
              return const Scaffold(body: Text('Tracker'));
            },
          ),
        ],
      );
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Repetir entrenamiento'));
      await tester.pumpAndSettle();

      expect(find.text('Tracker'), findsOneWidget);
      expect(api.created, isEmpty);
      final draft = received!.draft!;
      expect(draft.routineId, isNull);
      expect(draft.exercises.map((e) => e.exerciseName), [
        'Sentadilla',
        'Press banca',
      ]);
      expect(draft.sets!.map((set) => set.weightKg), [100, 110, 60]);
      expect(draft.sets!.map((set) => set.reps), [5, 3, 10]);
    });

    testWidgets('las acciones siguen la jerarquía Repetir > Editar/Compartir', (
      tester,
    ) async {
      await _pump(tester, FakeWorkoutsRepository(sessions: [fakeSession()]));
      await tester.pumpAndSettle();

      expect(
        find.widgetWithText(PrimaryButton, 'Repetir entrenamiento'),
        findsOneWidget,
      );
      expect(find.widgetWithText(PrimaryButton, 'Compartir'), findsNothing);
      expect(find.widgetWithText(SecondaryButton, 'Editar'), findsOneWidget);
      expect(find.widgetWithText(SecondaryButton, 'Compartir'), findsOneWidget);
      await _scrollTo(tester, find.text('Eliminar sesión'));
      final delete = tester.widget<SecondaryButton>(
        find.widgetWithText(SecondaryButton, 'Eliminar sesión'),
      );
      expect(delete.variant, SecondaryButtonVariant.destructive);
    });

    testWidgets('sin series identificables muestra el aviso y no navega', (
      tester,
    ) async {
      await _pump(tester, FakeWorkoutsRepository(sessions: [fakeSession()]));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Repetir entrenamiento'));
      await tester.pumpAndSettle();

      expect(find.text(workoutRepeatUnavailableMessage), findsOneWidget);
      expect(find.text('Sesión'), findsOneWidget);
    });
  });

  testWidgets('un 404 muestra el aviso y permite volver al listado', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/app/entrenamientos/otra',
      routes: [
        GoRoute(
          path: '/app/entrenamientos',
          builder: (context, state) =>
              const Scaffold(body: Text('Listado de sesiones')),
        ),
        GoRoute(
          path: '/app/entrenamientos/:id',
          builder: (context, state) => WorkoutDetailPage(
            sessionId: state.pathParameters['id']!,
            repository: FakeWorkoutsRepository(
              sessions: const [],
              getError: const WorkoutNotFoundException(),
            ),
          ),
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    expect(find.text('Esta sesión no está disponible'), findsOneWidget);
    expect(find.text('Reintentar'), findsNothing);
    expect(find.text('Duración'), findsNothing);

    await tester.tap(find.text('Volver al listado'));
    await tester.pumpAndSettle();

    expect(find.text('Listado de sesiones'), findsOneWidget);
  });

  testWidgets('si falla el historial el resumen sigue visible', (tester) async {
    await _pump(
      tester,
      FakeWorkoutsRepository(
        sessions: [fakeSession()],
        listError: const AuthApiException('No se pudo conectar'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1,600 kg'), findsOneWidget);
    await _scrollTo(tester, find.text('No se pudo cargar la comparación.'));
    expect(find.text('No se pudo cargar la comparación.'), findsOneWidget);
  });

  testWidgets('duración actual nula en la comparación muestra «Sin dato»', (
    tester,
  ) async {
    final previous = fakeSession(
      id: 'anterior',
      startedAt: detailStart.subtract(const Duration(days: 2)),
    );
    await _pump(
      tester,
      FakeWorkoutsRepository(sessions: [fakeSession(duration: null), previous]),
    );
    await tester.pumpAndSettle();

    await _scrollTo(tester, find.text('Sin dato'));
    expect(find.text('Sin dato'), findsWidgets);
  });
}

class _RecordingWorkoutsApi implements WorkoutsApi {
  @override
  Future<WorkoutSession> update(String id, Map<String, dynamic> payload) async {
    updates.add(payload);
    return repeatableSession();
  }

  @override
  Future<void> delete(String id) async {
    deleted.add(id);
  }

  final updates = <Map<String, dynamic>>[];
  final deleted = <String>[];
  final created = <WorkoutSessionDraft>[];

  @override
  Future<List<WorkoutSession>> list() async => const [];

  @override
  Future<WorkoutPage> fetchPage({
    int page = 1,
    int pageSize = WorkoutsApi.defaultPageSize,
    DateTime? to,
    String? toId,
  }) async =>
      WorkoutPage(items: const [], total: 0, page: page, pageSize: pageSize);

  @override
  Future<WorkoutSession> getById(String id) => throw UnimplementedError();

  @override
  Future<WorkoutSession> create(WorkoutSessionDraft draft) async {
    created.add(draft);
    return WorkoutSession(
      id: 'nueva',
      userId: 'u1',
      startedAt: draft.startedAt,
      endedAt: null,
      notes: draft.notes,
      createdAt: draft.startedAt,
      updatedAt: draft.startedAt,
    );
  }

  @override
  Future<WorkoutSession> createWithPayload(Map<String, dynamic> payload) async {
    final startedAt =
        DateTime.tryParse('${payload['startedAt']}') ??
        DateTime.utc(2026, 11, 10, 18);
    return WorkoutSession(
      id: 'nueva',
      userId: 'u1',
      startedAt: startedAt,
      endedAt: null,
      notes: payload['notes'] as String?,
      createdAt: startedAt,
      updatedAt: startedAt,
    );
  }
}

Map<String, dynamic> _sessionJson() => {
  'id': 'actual',
  'userId': 'u1',
  'startedAt': '2026-11-04T10:00:00.000Z',
  'endedAt': '2026-11-04T11:15:00.000Z',
  'notes': 'Pierna',
  'createdAt': '2026-11-04T10:00:00.000Z',
  'updatedAt': '2026-11-04T11:15:00.000Z',
};
