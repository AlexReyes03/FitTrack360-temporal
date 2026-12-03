import 'package:fit_track_360/core/network/api_client.dart';
import 'package:fit_track_360/core/widgets/offline_banner.dart';
import 'package:fit_track_360/core/widgets/remote_state_views.dart';
import 'package:fit_track_360/features/auth/data/auth_api.dart';
import 'package:fit_track_360/features/exercises/data/exercises_api.dart';
import 'package:fit_track_360/features/exercises/presentation/exercise_detail_page.dart';
import 'package:fit_track_360/features/exercises/presentation/widgets/exercise_media_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../settings/fakes.dart' show FakeConnectivityService;
import 'support/exercise_test_support.dart';

Future<void> pumpDetail(
  WidgetTester tester, {
  required MockClient client,
  String id = '0001',
  FakeConnectivityService? connectivity,
}) async {
  // Superficie alta para que el ListView construya también las secciones de
  // abajo (pasos, errores comunes, atribución).
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final api = ExercisesApi(
    ApiClient(storage: FakeSessionStorage(), httpClient: client),
  );
  final router = GoRouter(
    initialLocation: '/app/ejercicios/$id',
    routes: [
      GoRoute(
        path: '/app/ejercicios',
        builder: (context, state) => const Text('Catálogo'),
      ),
      GoRoute(
        path: '/app/ejercicios/:id',
        builder: (context, state) => ExerciseDetailPage(
          exerciseId: state.pathParameters['id']!,
          api: api,
          connectivityService: connectivity ?? FakeConnectivityService(),
        ),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const Text('Pantalla login'),
      ),
    ],
  );
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
}

Future<void> flush(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

/// URL de la imagen que está pintando el widget con esa [key].
String? imageUrlFor(WidgetTester tester, Key key) {
  final finder = find.byKey(key);
  if (finder.evaluate().isEmpty) return null;
  final widget = tester.widget<Image>(finder);
  final provider = widget.image;
  return provider is NetworkImage ? provider.url : null;
}

void main() {
  testWidgets('muestra el detalle completo', (tester) async {
    await pumpDetail(
      tester,
      client: MockClient(
        (request) async => jsonResponse(
          exerciseJson(
            nameEs: 'Sentadilla 3/4',
            level: 'beginner',
            instructionsEs:
                'Túmbate sobre tu espalda con las rodillas flexionadas.',
            instructionStepsEs: const [
              'Túmbate sobre tu espalda.',
              'Levanta el torso.',
            ],
            secondaryMuscles: const ['hip flexors', 'lower back'],
            muscleGroup: 'hip flexors',
            commonErrors: 'No curvar la espalda.',
          ),
        ),
      ),
    );
    await flush(tester);

    // Título en español y nombre original como subtítulo.
    final title = tester.getTopLeft(find.text('Sentadilla 3/4'));
    final subtitle = tester.getTopLeft(find.text('3/4 sit-up'));
    expect(title.dy, lessThan(subtitle.dy));
    expect(find.text('Nivel: Principiante'), findsOneWidget);
    expect(find.text('Zona del cuerpo: Cintura'), findsOneWidget);
    expect(find.text('Equipo: Peso corporal'), findsOneWidget);
    expect(
      find.text('Túmbate sobre tu espalda con las rodillas flexionadas.'),
      findsOneWidget,
    );
    expect(find.text('Pasos'), findsOneWidget);
    expect(find.text('1.'), findsOneWidget);
    expect(find.text('Túmbate sobre tu espalda.'), findsOneWidget);
    expect(find.text('2.'), findsOneWidget);
    expect(find.text('Levanta el torso.'), findsOneWidget);
    expect(find.text('Músculo objetivo: Abdominales'), findsOneWidget);
    // muscleGroup se integra a los secundarios sin duplicar ni usar «Grupo».
    expect(
      find.text('Músculos secundarios: Flexores de cadera, Espalda baja'),
      findsOneWidget,
    );
    expect(find.textContaining('Grupo:'), findsNothing);
    expect(find.text('Objetivo: Abdominales'), findsNothing);
    expect(find.text('Errores comunes'), findsOneWidget);
    expect(find.text('No curvar la espalda.'), findsOneWidget);
    expect(find.text('Atribución'), findsOneWidget);
    expect(find.textContaining('Gym visual'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'H-19e de QA7: la imagen se anuncia con el nombre del ejercicio',
    (tester) async {
      final handle = tester.ensureSemantics();
      await pumpDetail(
        tester,
        client: MockClient(
          (request) async =>
              jsonResponse(exerciseJson(nameEs: 'Sentadilla 3/4')),
        ),
      );
      await flush(tester);

      final media = tester
          .getSemantics(
            find.bySemanticsLabel('Demostración del ejercicio Sentadilla 3/4'),
          )
          .getSemanticsData();
      expect(media.flagsCollection.isImage, isTrue);
      handle.dispose();
    },
  );

  testWidgets('no duplica el texto entre «Instrucciones» y «Pasos»', (
    tester,
  ) async {
    const steps = [
      'Túmbate sobre tu espalda con las rodillas flexionadas.',
      'Levanta el torso hasta formar 45 grados.',
    ];
    await pumpDetail(
      tester,
      client: MockClient(
        (request) async => jsonResponse(
          exerciseJson(
            instructionsEs: steps.join(' '),
            instructionStepsEs: steps,
          ),
        ),
      ),
    );
    await flush(tester);

    expect(find.text('Instrucciones'), findsNothing);
    expect(find.text(steps.join(' ')), findsNothing);
    expect(find.text('Pasos'), findsOneWidget);
    expect(find.text(steps.first), findsOneWidget);
    expect(find.text(steps.last), findsOneWidget);
  });

  testWidgets('oculta los campos opcionales ausentes', (tester) async {
    await pumpDetail(
      tester,
      client: MockClient((request) async => jsonResponse(exerciseJson())),
    );
    await flush(tester);

    expect(find.text('3/4 sit-up'), findsOneWidget);
    expect(find.textContaining('Nivel:'), findsNothing);
    expect(find.text('Instrucciones'), findsNothing);
    expect(find.text('Pasos'), findsNothing);
    expect(find.text('Errores comunes'), findsNothing);
    expect(find.textContaining('Músculos secundarios:'), findsNothing);
    expect(find.textContaining('Grupo:'), findsNothing);
    // La atribución no es opcional: siempre se muestra.
    expect(find.textContaining('Gym visual'), findsOneWidget);
  });

  testWidgets('usa el GIF animado cuando existe', (tester) async {
    await pumpDetail(
      tester,
      client: MockClient((request) async => jsonResponse(exerciseJson())),
    );
    await flush(tester);

    expect(imageUrlFor(tester, ExerciseMediaView.gifKey), isNotNull);
    expect(
      imageUrlFor(tester, ExerciseMediaView.gifKey),
      endsWith('/static/exercises/videos/0001-2gPfomN.gif'),
    );
  });

  testWidgets('cae a la imagen JPG cuando no hay GIF', (tester) async {
    await pumpDetail(
      tester,
      client: MockClient(
        (request) async => jsonResponse(exerciseJson(gifFile: '')),
      ),
    );
    await flush(tester);

    expect(find.byKey(ExerciseMediaView.gifKey), findsNothing);
    expect(
      imageUrlFor(tester, ExerciseMediaView.imageKey),
      endsWith('/static/exercises/images/0001-2gPfomN.jpg'),
    );
  });

  testWidgets('un 404 muestra el mensaje propio del catálogo', (tester) async {
    await pumpDetail(
      tester,
      client: MockClient(
        (request) async => jsonResponse({'message': 'not found'}, status: 404),
      ),
    );
    await flush(tester);

    expect(find.text(ExercisesApi.notFoundMessage), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
    expect(find.byType(RemoteErrorView), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
  });

  testWidgets('la carga usa RemoteLoadingView y no un spinner suelto', (
    tester,
  ) async {
    await pumpDetail(
      tester,
      client: MockClient((request) async {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        return jsonResponse(exerciseJson());
      }),
    );
    await tester.pump();

    expect(find.byType(RemoteLoadingView), findsOneWidget);
    expect(find.text('Cargando ejercicio…'), findsOneWidget);
    await flush(tester);
  });

  testWidgets('sin conexión muestra el banner offline y su Reintentar '
      'recarga el detalle', (tester) async {
    var calls = 0;
    final connectivity = FakeConnectivityService(online: false);
    await pumpDetail(
      tester,
      connectivity: connectivity,
      client: MockClient((request) async {
        calls++;
        if (calls == 1) throw http.ClientException('sin red');
        return jsonResponse(exerciseJson());
      }),
    );
    await flush(tester);

    expect(find.byType(OfflineBanner), findsOneWidget);
    expect(find.text('Sin conexión'), findsOneWidget);

    connectivity.online = true;
    await tester.tap(find.bySemanticsLabel('Reintentar conexión'));
    await flush(tester);

    expect(calls, 2);
    expect(find.text('Sin conexión'), findsNothing);
    expect(find.text('3/4 sit-up'), findsOneWidget);
  });

  testWidgets('reintenta el detalle tras un error de red', (tester) async {
    var calls = 0;
    await pumpDetail(
      tester,
      client: MockClient((request) async {
        calls++;
        if (calls == 1) throw http.ClientException('sin red');
        return jsonResponse(exerciseJson());
      }),
    );
    await flush(tester);

    expect(find.text(apiNetworkErrorMessage), findsOneWidget);

    await tester.tap(find.text('Reintentar'));
    await flush(tester);

    expect(calls, 2);
    expect(find.text('3/4 sit-up'), findsOneWidget);
  });

  testWidgets('sesión expirada manda a login', (tester) async {
    await pumpDetail(
      tester,
      client: MockClient((request) async => jsonResponse({}, status: 401)),
    );
    await flush(tester);

    expect(find.text('Pantalla login'), findsOneWidget);
  });

  testWidgets('el botón volver regresa al catálogo', (tester) async {
    await pumpDetail(
      tester,
      client: MockClient((request) async => jsonResponse(exerciseJson())),
    );
    await flush(tester);

    await tester.tap(find.byTooltip('Volver'));
    await flush(tester);

    expect(find.text('Catálogo'), findsOneWidget);
  });
}
