import 'dart:async';

import 'package:fit_track_360/core/widgets/app_refresh_indicator.dart';
import 'package:fit_track_360/core/widgets/remote_state_views.dart';
import 'package:fit_track_360/design_system/components/glass_surface.dart';
import 'package:fit_track_360/design_system/components/page_header.dart';
import 'package:fit_track_360/design_system/tokens/app_spacing.dart';
import 'package:fit_track_360/features/auth/data/auth_api.dart';
import 'package:fit_track_360/features/routines/data/routines_reader.dart';
import 'package:fit_track_360/features/routines/presentation/routine_detail_page.dart';
import 'package:fit_track_360/features/routines/presentation/routines_page.dart';
import 'package:fit_track_360/features/routines/presentation/widgets/routine_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../settings/fakes.dart' show FakeConnectivityService;
import 'support/fake_routines_reader.dart';

/// Rutinas (lista y detalle) en el design system (UX-02/03/06, retoma #245).

const _fuerza = RoutineSummary(
  id: 'r1',
  name: 'Fuerza',
  notes: 'Empuje',
  exerciseCount: 2,
  targetSetCount: 7,
);

RoutineDetail _detail({String name = 'Full body'}) => RoutineDetail.fromJson({
  'id': 'r1',
  'name': name,
  'notes': 'Tres días',
  'exercises': [
    {
      'exerciseId': 'e1',
      'position': 1,
      'exerciseName': 'Sentadilla',
      'targetSets': 4,
      'targetReps': 8,
    },
  ],
});

Future<void> _pump(
  WidgetTester tester,
  FakeRoutinesReader reader, {
  String initialLocation = '/app/rutinas',
  FakeConnectivityService? connectivity,
  bool settle = true,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final service = connectivity ?? FakeConnectivityService();
  final router = GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const Scaffold(body: Text('login')),
      ),
      GoRoute(
        path: '/app/rutinas',
        builder: (context, state) =>
            RoutinesPage(reader: reader, connectivityService: service),
      ),
      GoRoute(
        path: '/app/rutinas/:id',
        builder: (context, state) => RoutineDetailPage(
          routineId: state.pathParameters['id']!,
          reader: reader,
          connectivityService: service,
        ),
      ),
    ],
  );
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  if (settle) await tester.pumpAndSettle();
}

Future<void> _pullToRefresh(WidgetTester tester) async {
  await tester.fling(find.byType(ListView), const Offset(0, 1000), 1000);
  await tester.pumpAndSettle();
}

void main() {
  group('Rutinas (lista)', () {
    testWidgets('usa PageHeader con título y subtítulo', (tester) async {
      await _pump(tester, FakeRoutinesReader(routines: [_fuerza]));

      expect(find.widgetWithText(PageHeader, 'Rutinas'), findsOneWidget);
      expect(find.text('Tus plantillas de entrenamiento.'), findsOneWidget);
      expect(find.byType(IconButton), findsNothing);
    });

    testWidgets('sin red muestra el banner offline común', (tester) async {
      await _pump(
        tester,
        FakeRoutinesReader(routines: [_fuerza]),
        connectivity: FakeConnectivityService(online: false),
      );
      expect(find.text('Sin conexión'), findsOneWidget);
    });

    testWidgets('al recuperar la red tras un fallo recarga sola', (
      tester,
    ) async {
      final connectivity = FakeConnectivityService(online: false);
      final reader = FakeRoutinesReader(
        listError: const AuthApiException('Sin conexión'),
      );
      await _pump(tester, reader, connectivity: connectivity);
      expect(find.byType(RemoteErrorView), findsOneWidget);

      reader
        ..listError = null
        ..routines = [_fuerza];
      connectivity.emit(true);
      await tester.pumpAndSettle();

      expect(find.byType(RemoteErrorView), findsNothing);
      expect(find.text('Fuerza'), findsOneWidget);
    });

    testWidgets('mientras carga muestra la vista común de carga', (
      tester,
    ) async {
      final reader = FakeRoutinesReader()..listGate = Completer();
      await _pump(tester, reader, settle: false);
      await tester.pump();

      expect(find.byType(RemoteLoadingView), findsOneWidget);
      reader.listGate!.complete([_fuerza]);
      await tester.pumpAndSettle();
      expect(find.byType(RoutineCard), findsOneWidget);
    });

    testWidgets('jalar para actualizar recarga sin vaciar la lista', (
      tester,
    ) async {
      final reader = FakeRoutinesReader(routines: [_fuerza]);
      await _pump(tester, reader);
      expect(find.byType(AppRefreshIndicator), findsOneWidget);

      reader.routines = [
        _fuerza,
        const RoutineSummary(id: 'r2', name: 'Pierna'),
      ];
      await _pullToRefresh(tester);
      expect(reader.listCalls, 2);
      expect(find.text('Pierna'), findsOneWidget);

      reader.listError = const AuthApiException('Sin conexión');
      await _pullToRefresh(tester);

      expect(find.byKey(const Key('routines-refresh-error')), findsOneWidget);
      expect(find.text('Fuerza'), findsOneWidget);
      expect(find.text('Pierna'), findsOneWidget);
    });

    testWidgets('la tarjeta es un botón de ≥ 48 dp con su texto y padding '
        'común', (tester) async {
      final handle = tester.ensureSemantics();
      final reader = FakeRoutinesReader(
        routines: [_fuerza],
        detail: _detail(name: 'Fuerza'),
      );
      await _pump(tester, reader);

      final card = find.byType(RoutineCard);
      expect(tester.getSize(card).height, greaterThanOrEqualTo(48));
      final surface = tester.widget<GlassSurface>(
        find.descendant(of: card, matching: find.byType(GlassSurface)),
      );
      expect(surface.padding, const EdgeInsets.all(AppSpacing.cardPadding));

      final data = tester.getSemantics(card).getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      expect(data.label, contains('Fuerza'));
      expect(data.label, contains('2 ejercicios'));

      tester.semantics.tap(find.semantics.byLabel(RegExp('Fuerza')));
      await tester.pumpAndSettle();
      expect(reader.lastRequestedId, 'r1');
      handle.dispose();
    });
  });

  group('Rutina (detalle)', () {
    testWidgets('mientras carga muestra la vista común, sin spinner suelto', (
      tester,
    ) async {
      final reader = FakeRoutinesReader()..detailGate = Completer();
      await _pump(
        tester,
        reader,
        initialLocation: '/app/rutinas/r1',
        settle: false,
      );
      await tester.pump();

      expect(find.byType(RemoteLoadingView), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(RemoteLoadingView),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      reader.detailGate!.complete(_detail());
      await tester.pumpAndSettle();
      expect(find.widgetWithText(PageHeader, 'Full body'), findsOneWidget);
    });

    testWidgets('un error usa la vista común con «Reintentar»', (tester) async {
      final reader = FakeRoutinesReader(detailError: Exception('red'));
      await _pump(tester, reader, initialLocation: '/app/rutinas/r1');

      expect(find.byType(RemoteErrorView), findsOneWidget);
      expect(
        find.text(
          'No se pudo conectar. Revisa tu conexión e inténtalo de nuevo.',
        ),
        findsOneWidget,
      );
      expect(find.byType(TextButton), findsNothing);
      expect(find.widgetWithText(PageHeader, 'Rutina'), findsOneWidget);
    });

    testWidgets('sin red muestra el banner offline común', (tester) async {
      await _pump(
        tester,
        FakeRoutinesReader(detail: _detail()),
        initialLocation: '/app/rutinas/r1',
        connectivity: FakeConnectivityService(online: false),
      );
      expect(find.text('Sin conexión'), findsOneWidget);
    });

    testWidgets('jalar para actualizar conserva la rutina si falla', (
      tester,
    ) async {
      final reader = FakeRoutinesReader(detail: _detail());
      await _pump(tester, reader, initialLocation: '/app/rutinas/r1');

      reader.detailError = const AuthApiException('Sin conexión');
      await _pullToRefresh(tester);

      expect(reader.detailCalls, 2);
      expect(find.byKey(const Key('routine-refresh-error')), findsOneWidget);
      expect(find.text('Sentadilla'), findsOneWidget);
      expect(find.text('Iniciar entrenamiento'), findsOneWidget);
    });

    testWidgets('el título de la sección de ejercicios es encabezado', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        FakeRoutinesReader(detail: _detail()),
        initialLocation: '/app/rutinas/r1',
      );

      final data = tester
          .getSemantics(find.text('Ejercicios (1)'))
          .getSemanticsData();
      expect(data.flagsCollection.isHeader, isTrue);
      handle.dispose();
    });
  });
}
