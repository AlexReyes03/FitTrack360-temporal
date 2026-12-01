import 'package:fit_track_360/app/app.dart';
import 'package:fit_track_360/design_system/components/app_snack_bar.dart';
import 'package:fit_track_360/features/home/presentation/app_shell_page.dart';
import 'package:fit_track_360/features/home/presentation/widgets/glass_bottom_nav_bar.dart';
import 'package:fit_track_360/features/notifications/data/push_device_lifecycle_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _NoopPushDevice implements PushDeviceLifecycle {
  @override
  Future<void> syncForActiveSession({
    required bool notificationsEnabled,
    bool requestPermissionIfNeeded = false,
  }) async {}

  @override
  Future<void> deactivateAndRevoke() async {}

  @override
  Future<void> dispose() async {}
}

/// QA-03: `showAppSnackBar` lanzado desde una pestaña del shell real flota
/// por encima de la barra inferior en vez de taparla.
GoRouter _shellRouter() {
  StatefulShellBranch branch(String path, Widget child) => StatefulShellBranch(
    routes: [GoRoute(path: path, builder: (context, state) => child)],
  );

  return GoRouter(
    initialLocation: '/app/entrenamientos',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => AppShellPage(
          navigationShell: navigationShell,
          pushDeviceService: _NoopPushDevice(),
        ),
        branches: [
          branch('/app', const Text('vista-inicio')),
          branch(
            '/app/entrenamientos',
            Builder(
              builder: (context) => TextButton(
                onPressed: () => showAppSnackBar(
                  context,
                  message: 'Entrenamiento registrado',
                ),
                child: const Text('avisar'),
              ),
            ),
          ),
          branch('/app/comidas', const Text('vista-comidas')),
          branch('/app/ejercicios', const Text('vista-ejercicios')),
          branch('/app/progreso', const Text('vista-progreso')),
          branch('/app/perfil', const Text('vista-perfil')),
        ],
      ),
    ],
  );
}

Future<void> _showSnack(WidgetTester tester) async {
  final router = _shellRouter();
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MaterialApp.router(theme: fitTrackDarkTheme, routerConfig: router),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('avisar'));
  await tester.pumpAndSettle();
  expect(find.text('Entrenamiento registrado'), findsOneWidget);
}

void _expectAboveBar(WidgetTester tester) {
  final barRect = tester.getRect(find.byType(GlassBottomNavBar));
  // El widget SnackBar incluye su margen; la superficie visible es su
  // Material.
  final snackRect = tester.getRect(
    find
        .descendant(of: find.byType(SnackBar), matching: find.byType(Material))
        .first,
  );
  expect(
    snackRect.bottom,
    lessThanOrEqualTo(barRect.top),
    reason: 'el snackbar no debe tapar la barra de pestañas',
  );
  // Flota justo encima, no a media pantalla.
  expect(barRect.top - snackRect.bottom, lessThanOrEqualTo(24));
}

void main() {
  testWidgets('el snackbar flota por encima de la barra de pestañas', (
    tester,
  ) async {
    await _showSnack(tester);
    _expectAboveBar(tester);
  });

  testWidgets('con área segura inferior (iPhone) sigue encima de la barra', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(bottom: 102);
    tester.view.viewPadding = const FakeViewPadding(bottom: 102);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);

    await _showSnack(tester);
    _expectAboveBar(tester);
  });

  testWidgets('la barra sigue respondiendo con el snackbar visible', (
    tester,
  ) async {
    await _showSnack(tester);

    await tester.tap(
      find.descendant(
        of: find.byType(GlassBottomNavBar),
        matching: find.text('Inicio'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('vista-inicio'), findsOneWidget);
  });
}
