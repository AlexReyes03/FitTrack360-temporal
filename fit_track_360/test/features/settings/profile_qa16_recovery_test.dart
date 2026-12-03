import 'package:fit_track_360/core/widgets/remote_state_views.dart';
import 'package:fit_track_360/features/auth/data/auth_api.dart'
    show apiNetworkErrorMessage;
import 'package:fit_track_360/features/auth/data/logout_service.dart';
import 'package:fit_track_360/features/home/presentation/widgets/app_shell_tab_scope.dart';
import 'package:fit_track_360/features/settings/presentation/profile_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;

import 'fakes.dart';

/// QA-16 (N-03): si la app abrió sin backend, Perfil se recupera solo al
/// volver la conexión, al regresar a la pestaña o deslizando hacia abajo, y
/// el error usa el mismo texto del glosario que el resto de las pestañas.
void main() {
  late FakeProfileRepository repo;
  late FakeConnectivityService connectivity;
  late ValueNotifier<int> tab;

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    repo = FakeProfileRepository()
      ..fetchError = http.ClientException('sin backend');
    connectivity = FakeConnectivityService(online: true);
    tab = ValueNotifier<int>(appShellProfileTabIndex);
    addTearDown(tab.dispose);
    final router = GoRouter(
      initialLocation: '/app/perfil',
      routes: [
        GoRoute(
          path: '/app/perfil',
          builder: (context, state) => AppShellTabScope(
            currentTab: tab,
            child: ProfilePage(
              repository: repo,
              reminderService: FakeReminderService(),
              biometricService: FakeBiometricService(),
              exportSharer: FakeExportSharer(),
              connectivityService: connectivity,
              pushDeviceService: FakePushDeviceLifecycle(),
              logoutService: LogoutService(
                storage: FakeSessionStorage(),
                revoke: ({required idToken}) async {},
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/login',
          builder: (context, state) => const Text('login'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
  }

  testWidgets('el error usa el texto común del glosario', (tester) async {
    await pump(tester);

    expect(find.byType(RemoteErrorView), findsOneWidget);
    expect(find.text('No se pudo cargar tu perfil'), findsOneWidget);
    expect(find.text(apiNetworkErrorMessage), findsOneWidget);
    expect(find.text('No pudimos cargar tu perfil.'), findsNothing);
  });

  testWidgets('al volver la conexión carga el perfil sin tocar «Reintentar»', (
    tester,
  ) async {
    await pump(tester);
    expect(repo.fetchCalls, 1);

    repo.fetchError = null;
    connectivity.emit(true);
    await tester.pumpAndSettle();

    expect(repo.fetchCalls, 2);
    expect(find.byType(RemoteErrorView), findsNothing);
    expect(find.byKey(const Key('profile-name')), findsOneWidget);
  });

  testWidgets('al regresar a la pestaña Perfil vuelve a pedir el perfil', (
    tester,
  ) async {
    await pump(tester);

    tab.value = 0;
    await tester.pumpAndSettle();
    repo.fetchError = null;
    tab.value = appShellProfileTabIndex;
    await tester.pumpAndSettle();

    expect(repo.fetchCalls, 2);
    expect(find.byKey(const Key('profile-name')), findsOneWidget);
  });

  testWidgets('deslizar hacia abajo también reintenta', (tester) async {
    await pump(tester);

    repo.fetchError = null;
    await tester.fling(find.byType(ListView), const Offset(0, 1000), 1000);
    await tester.pumpAndSettle();

    expect(repo.fetchCalls, 2);
    expect(find.byKey(const Key('profile-name')), findsOneWidget);
  });

  testWidgets('con el perfil cargado, volver a la pestaña no lo recarga', (
    tester,
  ) async {
    await pump(tester);
    repo.fetchError = null;
    connectivity.emit(true);
    await tester.pumpAndSettle();
    final calls = repo.fetchCalls;

    tab.value = 0;
    await tester.pumpAndSettle();
    tab.value = appShellProfileTabIndex;
    await tester.pumpAndSettle();

    // Solo se refresca el contador de sesiones (QA-07), no el formulario.
    expect(repo.fetchCalls, calls + 1);
    expect(find.byKey(const Key('profile-name')), findsOneWidget);
  });
}
