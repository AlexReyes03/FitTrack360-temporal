// UX fase B (P5): Ejercicios con los componentes y tokens del DS.
//
// Cubre #222/#284 (PageHeader), #223 (estados remotos comunes y
// pull-to-refresh en el catálogo) y #226 (áreas táctiles de 48 dp y
// semántica de botón).
import 'package:fit_track_360/core/network/api_client.dart';
import 'package:fit_track_360/core/widgets/app_refresh_indicator.dart';
import 'package:fit_track_360/core/widgets/remote_state_views.dart';
import 'package:fit_track_360/design_system/components/page_header.dart';
import 'package:fit_track_360/design_system/components/secondary_button.dart';
import 'package:fit_track_360/features/auth/data/auth_api.dart';
import 'package:fit_track_360/features/exercises/data/exercises_api.dart';
import 'package:fit_track_360/features/exercises/presentation/exercise_detail_page.dart';
import 'package:fit_track_360/features/exercises/presentation/exercises_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../settings/fakes.dart' show FakeConnectivityService;
import 'support/exercise_test_support.dart';

/// Monta el catálogo apilado sobre `/app` (como cuando se abre desde Inicio).
Future<void> _pumpCatalogue(
  WidgetTester tester, {
  required MockClient client,
}) async {
  final api = ExercisesApi(
    ApiClient(storage: FakeSessionStorage(), httpClient: client),
  );
  final router = GoRouter(
    initialLocation: '/app',
    routes: [
      GoRoute(
        path: '/app',
        builder: (context, state) => const Text('Inicio'),
        routes: [
          GoRoute(
            path: 'ejercicios',
            builder: (context, state) => ExercisesPage(
              api: api,
              connectivityService: FakeConnectivityService(),
            ),
          ),
          GoRoute(
            path: 'ejercicios/:id',
            builder: (context, state) => ExerciseDetailPage(
              exerciseId: state.pathParameters['id']!,
              api: api,
              connectivityService: FakeConnectivityService(),
            ),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  router.push('/app/ejercicios');
  await _flush(tester);
}

Future<void> _flush(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _pullToRefresh(WidgetTester tester, Finder from) async {
  await tester.fling(from, const Offset(0, 400), 1000);
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await _flush(tester);
}

void main() {
  group('catálogo', () {
    testWidgets('usa PageHeader con «Volver» anunciado una sola vez', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pumpCatalogue(
        tester,
        client: MockClient(
          (request) async => jsonResponse(pageJson([exerciseJson()])),
        ),
      );

      expect(find.widgetWithText(PageHeader, 'Ejercicios'), findsOneWidget);
      expect(find.bySemanticsLabel('Volver'), findsOneWidget);
      expect(find.byType(IconButton), findsNothing);

      await tester.tap(find.byTooltip('Volver'));
      await _flush(tester);
      expect(find.text('Inicio'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('pull-to-refresh recarga y conserva la lista', (tester) async {
      var calls = 0;
      await _pumpCatalogue(
        tester,
        client: MockClient((request) async {
          calls++;
          return jsonResponse(
            pageJson([exerciseJson(name: calls == 1 ? 'Antes' : 'Después')]),
          );
        }),
      );
      expect(find.byType(AppRefreshIndicator), findsOneWidget);
      expect(find.text('Antes'), findsOneWidget);

      await _pullToRefresh(tester, find.text('Antes'));

      expect(calls, 2);
      expect(find.text('Después'), findsOneWidget);
      expect(find.byType(RemoteLoadingView), findsNothing);
    });

    testWidgets('si la recarga falla conserva la lista y muestra el error '
        'en línea', (tester) async {
      var calls = 0;
      await _pumpCatalogue(
        tester,
        client: MockClient((request) async {
          calls++;
          if (calls == 2) throw http.ClientException('sin red');
          return jsonResponse(pageJson([exerciseJson()]));
        }),
      );

      await _pullToRefresh(tester, find.text('3/4 sit-up'));

      expect(find.text('3/4 sit-up'), findsOneWidget);
      expect(find.text('No se pudo actualizar'), findsOneWidget);
      final inline = tester.widget<RemoteErrorView>(
        find.byType(RemoteErrorView),
      );
      expect(inline.compact, isTrue);

      await tester.tap(find.widgetWithText(SecondaryButton, 'Reintentar'));
      await _flush(tester);

      expect(calls, 3);
      expect(find.text('No se pudo actualizar'), findsNothing);
      expect(find.text('3/4 sit-up'), findsOneWidget);
    });

    testWidgets('error inicial usa RemoteErrorView, copy del glosario y '
        'admite pull-to-refresh', (tester) async {
      var calls = 0;
      await _pumpCatalogue(
        tester,
        client: MockClient((request) async {
          calls++;
          if (calls == 1) throw http.ClientException('sin red');
          return jsonResponse(pageJson([exerciseJson()]));
        }),
      );

      expect(find.byType(RemoteErrorView), findsOneWidget);
      expect(find.text(apiNetworkErrorMessage), findsOneWidget);
      expect(find.byType(TextButton), findsNothing);

      await _pullToRefresh(tester, find.byType(RemoteErrorView));

      expect(calls, 2);
      expect(find.text('3/4 sit-up'), findsOneWidget);
    });

    testWidgets('vacío usa RemoteEmptyView', (tester) async {
      await _pumpCatalogue(
        tester,
        client: MockClient(
          (request) async => jsonResponse(pageJson(const [], total: 0)),
        ),
      );

      expect(find.byType(RemoteEmptyView), findsOneWidget);
      expect(
        find.text('El catálogo todavía no tiene ejercicios.'),
        findsOneWidget,
      );
    });

    testWidgets('filtros, «Limpiar filtros» y «Reintentar» de cargar más '
        'miden al menos 48 dp', (tester) async {
      await _pumpCatalogue(
        tester,
        client: MockClient((request) async {
          final page = int.parse(request.url.queryParameters['page']!);
          if (page == 2) throw http.ClientException('sin red');
          return jsonResponse(
            pageJson(
              List.generate(20, (i) => exerciseJson(id: '$i', name: 'E $i')),
              total: 40,
            ),
          );
        }),
      );

      for (final dropdown
          in find.byType(DropdownButton<String>).evaluate().toList()) {
        expect(
          tester.getSize(find.byWidget(dropdown.widget)).height,
          greaterThanOrEqualTo(48),
        );
      }

      await tester.enterText(find.byType(TextField), 'press');
      await tester.pump(const Duration(milliseconds: 400));
      await _flush(tester);
      final clear = find.widgetWithText(SecondaryButton, 'Limpiar filtros');
      expect(clear, findsOneWidget);
      expect(tester.getSize(clear).height, greaterThanOrEqualTo(48));

      await tester.drag(find.byType(ListView).last, const Offset(0, -3000));
      await _flush(tester);
      await tester.drag(find.byType(ListView).last, const Offset(0, -3000));
      await _flush(tester);

      final retry = find.bySemanticsLabel('Reintentar carga de ejercicios');
      expect(retry, findsOneWidget);
      final button = find.widgetWithText(SecondaryButton, 'Reintentar');
      expect(button, findsOneWidget);
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
    });

    testWidgets('la búsqueda envía con la tecla «Buscar» del teclado', (
      tester,
    ) async {
      final urls = <Uri>[];
      await _pumpCatalogue(
        tester,
        client: MockClient((request) async {
          urls.add(request.url);
          return jsonResponse(pageJson([exerciseJson()]));
        }),
      );

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.textInputAction, TextInputAction.search);

      await tester.enterText(find.byType(TextField), 'squat');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await _flush(tester);

      expect(urls.last.queryParameters['q'], 'squat');
    });
  });

  group('detalle', () {
    testWidgets('usa PageHeader con «Volver» anunciado una sola vez', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final api = ExercisesApi(
        ApiClient(
          storage: FakeSessionStorage(),
          httpClient: MockClient(
            (request) async => jsonResponse(exerciseJson()),
          ),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: ExerciseDetailPage(
            exerciseId: '0001',
            api: api,
            connectivityService: FakeConnectivityService(),
          ),
        ),
      );
      await _flush(tester);

      expect(find.widgetWithText(PageHeader, 'Ejercicio'), findsOneWidget);
      expect(find.bySemanticsLabel('Volver'), findsOneWidget);
      expect(find.byType(IconButton), findsNothing);
      semantics.dispose();
    });
  });
}
