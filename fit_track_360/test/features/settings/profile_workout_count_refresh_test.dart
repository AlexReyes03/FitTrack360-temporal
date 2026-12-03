import 'package:fit_track_360/design_system/widgets/ds_text_field.dart';
import 'package:fit_track_360/features/auth/data/logout_service.dart';
import 'package:fit_track_360/features/home/presentation/widgets/app_shell_tab_scope.dart';
import 'package:fit_track_360/features/settings/presentation/profile_page.dart';
import 'package:fit_track_360/features/settings/presentation/profile_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'fakes.dart';

/// QA-07 (#294): «Sesiones de entrenamiento registradas» debe reflejar las
/// sesiones guardadas o eliminadas sin volver a iniciar sesión.
ProfileViewModel _vm(FakeProfileRepository repository) => ProfileViewModel(
  profileRepository: repository,
  reminderService: FakeReminderService(),
  biometricService: FakeBiometricService(),
  logoutService: LogoutService(
    storage: FakeSessionStorage(),
    revoke: ({required idToken}) async {},
  ),
  exportSharer: FakeExportSharer(),
);

void main() {
  group('ProfileViewModel.refreshWorkoutCount', () {
    test('actualiza el contador sin pasar por loading', () async {
      final repo = FakeProfileRepository(workouts: 3);
      final vm = _vm(repo);
      await vm.load();
      final before = vm.state;

      repo.workouts = 4;
      final states = <Object>[];
      vm.addListener(() => states.add(vm.state));
      await vm.refreshWorkoutCount();

      expect(vm.workoutCount, 4);
      // El perfil (y con él el formulario) no se toca ni pasa por loading.
      expect(identical(vm.state, before), isTrue);
      expect(states.every((s) => identical(s, before)), isTrue);
      vm.dispose();
    });

    test('si el API falla conserva el último contador', () async {
      final repo = FakeProfileRepository(workouts: 3);
      final vm = _vm(repo);
      await vm.load();

      repo.fetchError = Exception('sin red');
      await vm.refreshWorkoutCount();

      expect(vm.workoutCount, 3);
      vm.dispose();
    });

    test('no hace nada mientras el perfil aún no carga', () async {
      final repo = FakeProfileRepository(workouts: 3);
      final vm = _vm(repo);

      await vm.refreshWorkoutCount();

      expect(repo.fetchCalls, 0);
      expect(vm.workoutCount, isNull);
      vm.dispose();
    });
  });

  testWidgets('al volver a la pestaña Perfil se refresca el contador', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakeProfileRepository(workouts: 0);
    final tab = ValueNotifier<int>(appShellProfileTabIndex);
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
              connectivityService: FakeConnectivityService(online: true),
              pushDeviceService: FakePushDeviceLifecycle(),
              logoutService: LogoutService(
                storage: FakeSessionStorage(),
                revoke: ({required idToken}) async {},
              ),
            ),
          ),
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(
      find.text('Sesiones de entrenamiento registradas: 0'),
      findsOneWidget,
    );

    // El usuario registra una sesión en Entrenos y vuelve a Perfil.
    tab.value = 1;
    await tester.pumpAndSettle();
    repo.workouts = 1;
    tab.value = appShellProfileTabIndex;
    await tester.pumpAndSettle();
    expect(
      find.text('Sesiones de entrenamiento registradas: 1'),
      findsOneWidget,
    );

    // Elimina la sesión y vuelve otra vez.
    tab.value = 1;
    await tester.pumpAndSettle();
    repo.workouts = 0;
    tab.value = appShellProfileTabIndex;
    await tester.pumpAndSettle();
    expect(
      find.text('Sesiones de entrenamiento registradas: 0'),
      findsOneWidget,
    );
  });

  group('QA-12 H-04: borrador sin guardar al cambiar de pestaña', () {
    Finder nameField() => find.descendant(
      of: find.widgetWithText(DsTextField, 'Nombre'),
      matching: find.byType(EditableText),
    );

    Future<(FakeProfileRepository, ValueNotifier<int>)> pump(
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 6000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = FakeProfileRepository();
      final tab = ValueNotifier<int>(appShellProfileTabIndex);
      addTearDown(tab.dispose);
      final router = GoRouter(
        initialLocation: '/app/perfil',
        routes: [
          GoRoute(
            path: '/app/perfil',
            builder: (context, state) => Scaffold(
              body: AppShellTabScope(
                currentTab: tab,
                child: ProfilePage(
                  repository: repo,
                  reminderService: FakeReminderService(),
                  biometricService: FakeBiometricService(),
                  exportSharer: FakeExportSharer(),
                  connectivityService: FakeConnectivityService(online: true),
                  pushDeviceService: FakePushDeviceLifecycle(),
                  logoutService: LogoutService(
                    storage: FakeSessionStorage(),
                    revoke: ({required idToken}) async {},
                  ),
                ),
              ),
            ),
          ),
        ],
      );
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      return (repo, tab);
    }

    String nameText(WidgetTester tester) =>
        tester.widget<EditableText>(nameField()).controller.text;

    testWidgets('al salir se descarta y al volver se avisa', (tester) async {
      final (repo, tab) = await pump(tester);
      await tester.enterText(nameField(), 'Borrador');
      await tester.pump();

      tab.value = 0;
      await tester.pumpAndSettle();
      expect(nameText(tester), sampleProfile.displayName);
      expect(find.text(profileDraftDiscardedMessage), findsNothing);

      tab.value = appShellProfileTabIndex;
      await tester.pump();
      expect(find.text(profileDraftDiscardedMessage), findsOneWidget);
      expect(nameText(tester), sampleProfile.displayName);

      // «Guardar cambios» ya no envía el borrador olvidado.
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      expect(repo.updates.where((u) => u.displayName == 'Borrador'), isEmpty);
    });

    testWidgets('sin cambios no se avisa nada', (tester) async {
      final (_, tab) = await pump(tester);
      tab.value = 0;
      await tester.pumpAndSettle();
      tab.value = appShellProfileTabIndex;
      await tester.pumpAndSettle();
      expect(find.text(profileDraftDiscardedMessage), findsNothing);
      expect(nameText(tester), sampleProfile.displayName);
    });
  });
}
