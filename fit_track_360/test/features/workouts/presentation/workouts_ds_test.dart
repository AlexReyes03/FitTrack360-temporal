import 'dart:async';
import 'dart:convert';

import 'package:fit_track_360/core/network/api_client.dart';

import 'package:fit_track_360/core/widgets/offline_banner.dart';
import 'package:fit_track_360/core/widgets/remote_state_views.dart';
import 'package:fit_track_360/design_system/components/page_header.dart';
import 'package:fit_track_360/design_system/components/primary_button.dart';
import 'package:fit_track_360/design_system/components/secondary_button.dart';
import 'package:fit_track_360/features/exercises/data/exercise.dart';
import 'package:fit_track_360/features/workouts/data/workout_session.dart';
import 'package:fit_track_360/features/workouts/domain/tracker_location_provider.dart';
import 'package:fit_track_360/features/workouts/presentation/tracker_page.dart';
import 'package:fit_track_360/features/workouts/presentation/tracker_session_page.dart';
import 'package:fit_track_360/features/workouts/presentation/widgets/workout_dialogs.dart';
import 'package:fit_track_360/features/workouts/presentation/widgets/workout_number_field.dart';
import 'package:fit_track_360/features/workouts/data/workouts_api.dart';
import 'package:fit_track_360/features/workouts/presentation/workout_detail_page.dart';
import 'package:fit_track_360/features/workouts/presentation/workouts_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../settings/fakes.dart' show FakeConnectivityService;
import '../fake_workouts_repository.dart';

/// UX fase B (P6): Entrenamientos y el tracker con componentes del DS.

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

/// Repositorio cuya carga del detalle no termina hasta [pending].
class _PendingRepository extends FakeWorkoutsRepository {
  _PendingRepository() : super(sessions: const []);

  final pending = Completer<WorkoutSession>();

  @override
  Future<WorkoutSession> getById(String id) => pending.future;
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

Future<void> _pumpDetail(
  WidgetTester tester,
  FakeWorkoutsRepository repository, {
  FakeConnectivityService? connectivity,
}) => tester.pumpWidget(
  MaterialApp(
    home: WorkoutDetailPage(
      sessionId: 'actual',
      repository: repository,
      connectivityService: connectivity ?? FakeConnectivityService(),
    ),
  ),
);

void main() {
  group('detalle de sesión', () {
    testWidgets('usa PageHeader y RemoteLoadingView mientras carga', (
      tester,
    ) async {
      final repository = _PendingRepository();
      await _pumpDetail(tester, repository);
      await tester.pump();

      expect(find.widgetWithText(PageHeader, 'Sesión'), findsOneWidget);
      expect(find.byType(RemoteLoadingView), findsOneWidget);
      expect(find.text('Cargando sesión…'), findsOneWidget);

      repository.pending.complete(fakeSession());
      await tester.pumpAndSettle();
      expect(find.byType(RemoteLoadingView), findsNothing);
    });

    testWidgets('un error usa RemoteErrorView y «Reintentar» recarga', (
      tester,
    ) async {
      final repository = FakeWorkoutsRepository(
        sessions: [fakeSession()],
        getError: Exception('sin red'),
      );
      await _pumpDetail(tester, repository);
      await tester.pumpAndSettle();

      expect(find.byType(RemoteErrorView), findsOneWidget);
      expect(find.byType(TextButton), findsNothing);

      repository.getError = null;
      final calls = repository.getCalls;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(repository.getCalls, greaterThan(calls));
      expect(find.byType(RemoteErrorView), findsNothing);
      expect(find.text('Repetir entrenamiento'), findsOneWidget);
    });

    testWidgets('sin conexión muestra el banner y recarga al volver la red', (
      tester,
    ) async {
      final connectivity = FakeConnectivityService(online: false);
      final repository = FakeWorkoutsRepository(
        sessions: [fakeSession()],
        getError: Exception('sin red'),
      );
      await _pumpDetail(tester, repository, connectivity: connectivity);
      await tester.pumpAndSettle();

      expect(find.byType(OfflineBanner), findsOneWidget);
      expect(find.text('Sin conexión'), findsOneWidget);

      repository.getError = null;
      connectivity.emit(true);
      await tester.pumpAndSettle();

      expect(find.text('Sin conexión'), findsNothing);
      expect(find.text('Repetir entrenamiento'), findsOneWidget);
    });

    testWidgets('las secciones del detalle se anuncian como encabezados', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pumpDetail(
        tester,
        FakeWorkoutsRepository(sessions: [fakeSession()]),
      );
      await tester.pumpAndSettle();

      for (final title in ['Sesión', 'Ejercicios']) {
        expect(
          tester.getSemantics(find.text(title)),
          isSemantics(label: title, isHeader: true),
          reason: '«$title» debe ser encabezado',
        );
      }
      handle.dispose();
    });
  });

  group('tracker', () {
    testWidgets('la cabecera del glosario y el CTA con «Guardando…»', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: TrackerPage(isFinishing: true)),
      );

      expect(
        find.widgetWithText(PageHeader, 'Entrenamiento en curso'),
        findsOneWidget,
      );
      expect(find.byTooltip('Volver'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byType(PrimaryButton),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      final finish = tester.widget<PrimaryButton>(find.byType(PrimaryButton));
      expect(finish.label, 'Finalizar entrenamiento');
      expect(finish.isLoading, isTrue);
      expect(finish.loadingLabel, 'Guardando…');
    });

    testWidgets('el título no se parte ni se trunca en 360 dp', (tester) async {
      tester.view
        ..physicalSize = const Size(360, 780) * 3
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: TrackerPage()));

      final title = tester.widget<Text>(find.text('Entrenamiento en curso'));
      expect(title.maxLines, 1);
      expect(title.softWrap, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin conexión el tracker muestra el banner', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: TrackerSessionPage(
            args: const TrackerSessionArgs(exercise: _crunch),
            workoutsRepository: FakeWorkoutsRepository(sessions: const []),
            locationProvider: _NoLocation(),
            connectivityService: FakeConnectivityService(online: false),
          ),
        ),
      );
      await tester.pump();
      // El banner entra con AnimatedSize (180 ms).
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(OfflineBanner), findsOneWidget);
      expect(find.text('Sin conexión'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('finalizar sin series completas avisa con showAppSnackBar', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: TrackerSessionPage(
            args: const TrackerSessionArgs(exercise: _crunch),
            workoutsRepository: FakeWorkoutsRepository(sessions: const []),
            locationProvider: _NoLocation(),
            connectivityService: FakeConnectivityService(),
          ),
        ),
      );
      await tester.pump();

      final finish = find.text('Finalizar entrenamiento');
      await tester.scrollUntilVisible(
        finish,
        300,
        scrollable: find
            .byWidgetPredicate(
              (widget) =>
                  widget is Scrollable &&
                  widget.axisDirection == AxisDirection.down,
            )
            .first,
      );
      await tester.tap(finish);
      await tester.pump();
      await tester.pump();

      expect(
        find.byKey(const ValueKey('app-snack-bar-danger')),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
      'repeticiones avanza con «Siguiente» y peso cierra con «Listo»',
      (tester) async {
        await tester.pumpWidget(const MaterialApp(home: TrackerPage()));
        await tester.scrollUntilVisible(
          find.text('Agregar serie'),
          300,
          scrollable: find
              .byWidgetPredicate(
                (widget) =>
                    widget is Scrollable &&
                    widget.axisDirection == AxisDirection.down,
              )
              .first,
        );

        final steppers = tester
            .widgetList<WorkoutStepperField>(find.byType(WorkoutStepperField))
            .toList();
        expect(
          steppers
              .where((field) => field.label == 'Repeticiones')
              .map((field) => field.textInputAction),
          everyElement(TextInputAction.next),
        );
        expect(
          steppers
              .where((field) => field.label.startsWith('Peso'))
              .map((field) => field.textInputAction),
          everyElement(TextInputAction.done),
        );
      },
    );
  });

  group('pestaña Entrenamientos', () {
    testWidgets('cabecera, «Ver rutinas» y «Nuevo» accesibles', (tester) async {
      final handle = tester.ensureSemantics();
      final client = ApiClient(
        storage: FakeSessionStorage(),
        httpClient: MockClient(
          (_) async => http.Response.bytes(utf8.encode('[]'), 200),
        ),
      );
      addTearDown(client.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: WorkoutsPage(
            api: WorkoutsApi(client),
            connectivityService: FakeConnectivityService(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.widgetWithText(PageHeader, 'Entrenamientos'), findsOneWidget);
      expect(
        tester.getSemantics(find.text('Entrenamientos')),
        isSemantics(label: 'Entrenamientos', isHeader: true),
      );
      expect(
        find.widgetWithText(SecondaryButton, 'Ver rutinas'),
        findsOneWidget,
      );
      expect(
        tester.getSemantics(find.text('Nuevo')),
        isSemantics(
          label: 'Registrar entrenamiento pasado',
          isButton: true,
          hasTapAction: true,
        ),
      );
      expect(find.byType(IconButton), findsNothing);
      handle.dispose();
    });
  });

  group('diálogos', () {
    testWidgets('las confirmaciones usan el diálogo glass del DS', (
      tester,
    ) async {
      bool? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Center(
              child: SecondaryButton(
                label: 'abrir',
                onPressed: () async =>
                    result = await showFinishWithPendingSetsDialog(
                      context,
                      pendingSets: 2,
                    ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();

      expect(find.text('¿Finalizar el entrenamiento?'), findsOneWidget);
      expect(
        find.widgetWithText(SecondaryButton, 'Seguir entrenando'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(PrimaryButton, 'Finalizar'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
    });
  });
}
