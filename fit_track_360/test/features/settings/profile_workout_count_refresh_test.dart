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
}
