import 'package:fit_track_360/design_system/components/glass_bottom_sheet.dart';
import 'package:fit_track_360/design_system/components/glass_dialog.dart';
import 'package:fit_track_360/design_system/tokens/app_colors.dart';
import 'package:fit_track_360/features/progress/presentation/widgets/photo_source_sheet.dart';
import 'package:fit_track_360/features/home/presentation/app_shell_page.dart';
import 'package:fit_track_360/features/home/presentation/widgets/glass_bottom_nav_bar.dart';
import 'package:fit_track_360/features/notifications/data/push_device_lifecycle_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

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

/// Regresión de #255: la hoja «Cámara / Galería» abierta desde Progreso debe
/// cubrir la barra inferior del shell real y bloquear el cambio de pestaña.
GoRouter _shellRouter() {
  StatefulShellBranch branch(String path, Widget child) => StatefulShellBranch(
    routes: [GoRoute(path: path, builder: (context, state) => child)],
  );

  return GoRouter(
    initialLocation: '/app/progreso',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => AppShellPage(
          navigationShell: navigationShell,
          pushDeviceService: _NoopPushDevice(),
        ),
        branches: [
          branch('/app', const Text('vista-inicio')),
          branch('/app/entrenamientos', const Text('vista-entrenamientos')),
          branch('/app/comidas', const Text('vista-comidas')),
          branch('/app/ejercicios', const Text('vista-ejercicios')),
          branch(
            '/app/progreso',
            Builder(
              builder: (context) => TextButton(
                onPressed: () => showPhotoSourceSheet(context),
                child: const Text('abrir-hoja'),
              ),
            ),
          ),
          branch('/app/perfil', const Text('vista-perfil')),
        ],
      ),
    ],
  );
}

Future<void> _openSheet(WidgetTester tester) async {
  final router = _shellRouter();
  addTearDown(router.dispose);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.pumpAndSettle();
  await tester.tap(find.text('abrir-hoja'));
  await tester.pumpAndSettle();
  expect(find.text('Cámara'), findsOneWidget);
}

void main() {
  testWidgets('la hoja y su scrim cubren la barra inferior del shell', (
    tester,
  ) async {
    await _openSheet(tester);

    final barRect = tester.getRect(find.byType(GlassBottomNavBar));
    final barrier = find.byWidgetPredicate(
      (w) => w is ModalBarrier && w.dismissible,
    );
    expect(barrier, findsOneWidget);
    final barrierRect = tester.getRect(barrier);
    expect(barrierRect.top, lessThanOrEqualTo(barRect.top));
    expect(barrierRect.bottom, greaterThanOrEqualTo(barRect.bottom));

    // Una prueba de impacto sobre la barra cae en la hoja o en su scrim, nunca
    // en la barra: la barra queda debajo de la hoja.
    final result = tester.hitTestOnBinding(barRect.center);
    final barRender = tester.renderObject(find.byType(GlassBottomNavBar));
    final barrierRender = tester.renderObject(barrier);
    final targets = result.path.map((entry) => entry.target).toList();
    expect(targets, isNot(contains(barRender)));
    final sheetRender = tester.renderObject(find.byType(BottomSheet));
    expect(
      targets.contains(barrierRender) || targets.contains(sheetRender),
      isTrue,
      reason: 'el toque sobre la barra debe caer en el scrim o en la hoja',
    );
  });

  testWidgets('tocar la barra con la hoja abierta no cambia de pestaña', (
    tester,
  ) async {
    await _openSheet(tester);

    await tester.tap(
      find.descendant(
        of: find.byType(GlassBottomNavBar),
        matching: find.text('Inicio'),
      ),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();

    expect(find.text('vista-inicio'), findsNothing);
    expect(find.text('abrir-hoja'), findsOneWidget);
    // El toque solo cerró la hoja; no queda abierta en otra pestaña.
    expect(find.text('Cámara'), findsNothing);
  });

  testWidgets('la hoja usa el estilo glass del DS con título (QA-03)', (
    tester,
  ) async {
    await _openSheet(tester);

    expect(find.byType(ListTile), findsNothing);
    expect(find.byType(GlassSheetAction), findsNWidgets(2));
    expect(find.text('Foto de progreso'), findsOneWidget);
    final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
    expect(sheet.backgroundColor, AppColors.bgMid);
    final barriers = tester.widgetList<ModalBarrier>(find.byType(ModalBarrier));
    expect(barriers.map((b) => b.color), contains(glassBarrierColor));
  });

  testWidgets('elegir «Galería» devuelve ImageSource.gallery', (tester) async {
    ImageSource? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  picked = await showPhotoSourceSheet(context),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Galería'));
    await tester.pumpAndSettle();

    expect(picked, ImageSource.gallery);
  });
}
