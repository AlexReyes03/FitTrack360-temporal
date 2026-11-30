import 'package:fit_track_360/features/auth/data/logout_service.dart';
import 'package:fit_track_360/features/home/presentation/app_shell_page.dart';
import 'package:fit_track_360/features/progress/presentation/progress_page.dart';
import 'package:fit_track_360/features/settings/presentation/profile_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../settings/fakes.dart';

/// Shell con Perfil y Progreso reales como pestañas y una ruta secundaria
/// que abre Progreso encima de otra página.
GoRouter _router() {
  final push = FakePushDeviceLifecycle();
  return GoRouter(
    initialLocation: '/app/perfil',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => AppShellPage(
          navigationShell: navigationShell,
          pushDeviceService: push,
        ),
        branches: [
          for (final path in const [
            '/app',
            '/app/entrenamientos',
            '/app/comidas',
            '/app/ejercicios',
          ])
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: path,
                  builder: (context, state) => Text('vista $path'),
                ),
              ],
            ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/app/progreso',
                builder: (context, state) => ProgressPage(onBack: () {}),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/app/perfil',
                builder: (context, state) => ProfilePage(
                  repository: FakeProfileRepository(),
                  reminderService: FakeReminderService(),
                  biometricService: FakeBiometricService(),
                  exportSharer: FakeExportSharer(),
                  connectivityService: FakeConnectivityService(online: true),
                  pushDeviceService: push,
                  logoutService: LogoutService(
                    storage: FakeSessionStorage(),
                    pushDeviceService: push,
                    revoke: ({required idToken}) async {},
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}

Finder get _back => find.byTooltip('Volver');

/// Reconstruye la vista mientras el diálogo está abierto (lo que ocurre, por
/// ejemplo, cuando el ViewModel notifica o el diálogo se cierra con fade).
Future<void> _rebuild(WidgetTester tester, Type page) async {
  tester.element(find.byType(page, skipOffstage: false)).markNeedsBuild();
  await tester.pump();
}

void main() {
  testWidgets(
    'Perfil como pestaña no muestra «Volver» detrás de un diálogo abierto',
    (tester) async {
      tester.view.physicalSize = const Size(900, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp.router(routerConfig: _router()));
      await tester.pumpAndSettle();
      expect(_back, findsNothing);

      final context = tester.element(find.byType(ProfilePage));
      showDialog<void>(
        context: context,
        builder: (_) => const AlertDialog(content: Text('¿Cerrar sesión?')),
      );
      await tester.pumpAndSettle();
      await _rebuild(tester, ProfilePage);

      expect(find.byTooltip('Volver', skipOffstage: false), findsNothing);
    },
  );

  testWidgets(
    'Progreso como pestaña no muestra «Volver» detrás de una hoja inferior',
    (tester) async {
      tester.view.physicalSize = const Size(900, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = _router();
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      router.go('/app/progreso');
      await tester.pumpAndSettle();
      expect(_back, findsNothing);

      // La hoja usa el navigator de la rama (useRootNavigator: false).
      final context = tester.element(find.byType(ProgressPage));
      showModalBottomSheet<void>(
        context: context,
        builder: (_) => const Text('Cámara o galería'),
      );
      await tester.pumpAndSettle();
      await _rebuild(tester, ProgressPage);

      expect(find.byTooltip('Volver', skipOffstage: false), findsNothing);
    },
  );

  testWidgets('fuera del shell Progreso sigue ofreciendo «Volver»', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/app/progreso',
      routes: [
        GoRoute(
          path: '/app/progreso',
          builder: (context, state) => ProgressPage(onBack: () {}),
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(_back, findsOneWidget);
  });
}
