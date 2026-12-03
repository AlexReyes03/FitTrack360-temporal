import 'dart:async';

import 'package:fit_track_360/core/widgets/app_refresh_indicator.dart';
import 'package:fit_track_360/core/widgets/offline_banner.dart';
import 'package:fit_track_360/core/widgets/remote_state_views.dart';
import 'package:fit_track_360/features/auth/data/auth_api.dart';
import 'package:fit_track_360/features/notifications/domain/app_notification.dart';
import 'package:fit_track_360/features/notifications/presentation/notifications_page.dart';
import 'package:fit_track_360/features/notifications/presentation/notifications_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../settings/fakes.dart' show FakeConnectivityService;
import 'support/fake_notifications_repository.dart';

Future<NotificationsViewModel> _pump(
  WidgetTester tester,
  FakeRefreshNotificationsRepository repository, {
  FakeConnectivityService? connectivity,
}) async {
  final viewModel = NotificationsViewModel(repository: repository);
  addTearDown(viewModel.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: NotificationsPage(
        viewModel: viewModel,
        connectivityService: connectivity ?? FakeConnectivityService(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return viewModel;
}

void main() {
  group('UX-03: estados remotos de Notificaciones', () {
    testWidgets('carga inicial usa RemoteLoadingView', (tester) async {
      final repository = FakeRefreshNotificationsRepository()
        ..fetchCompleter = Completer<List<AppNotification>>();
      final viewModel = NotificationsViewModel(repository: repository);
      addTearDown(viewModel.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: NotificationsPage(
            viewModel: viewModel,
            connectivityService: FakeConnectivityService(),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(RemoteLoadingView), findsOneWidget);
      expect(find.text('Cargando notificaciones…'), findsOneWidget);
    });

    testWidgets('sin avisos usa RemoteEmptyView', (tester) async {
      await _pump(tester, FakeRefreshNotificationsRepository());

      expect(find.byType(RemoteEmptyView), findsOneWidget);
      expect(find.text('Sin notificaciones'), findsOneWidget);
    });

    testWidgets('error de carga inicial usa RemoteErrorView con Reintentar', (
      tester,
    ) async {
      final repository = FakeRefreshNotificationsRepository(seed: refreshSeed())
        ..fetchError = Exception('sin red');
      await _pump(tester, repository);

      expect(find.byType(RemoteErrorView), findsOneWidget);

      repository.fetchError = null;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(find.text('Nuevo inicio de sesión'), findsOneWidget);
    });

    testWidgets('el filtro sin resultados usa RemoteEmptyView con acción', (
      tester,
    ) async {
      final repository = FakeRefreshNotificationsRepository(
        seed: [refreshSeed().last],
      );
      await _pump(tester, repository);

      await tester.tap(find.text('No leídas'));
      await tester.pumpAndSettle();

      // Copy por estado de lectura de #235 sobre el componente común.
      expect(find.byType(RemoteEmptyView), findsOneWidget);
      expect(find.text('Estás al día'), findsOneWidget);
      expect(find.text('Ver todas'), findsOneWidget);
    });

    testWidgets('pull-to-refresh recarga sin perder la lista', (tester) async {
      final repository = FakeRefreshNotificationsRepository(
        seed: refreshSeed(),
      );
      await _pump(tester, repository);
      expect(find.byType(AppRefreshIndicator), findsOneWidget);
      final before = repository.fetchCalls;

      await tester.fling(
        find.text('Nuevo inicio de sesión'),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();

      expect(repository.fetchCalls, before + 1);
      expect(find.text('Nuevo inicio de sesión'), findsOneWidget);
    });

    testWidgets('si la recarga falla con datos muestra error inline y '
        'conserva la lista', (tester) async {
      final repository = FakeRefreshNotificationsRepository(
        seed: refreshSeed(),
      );
      await _pump(tester, repository);
      repository.fetchError = Exception('sin red');

      await tester.fling(
        find.text('Nuevo inicio de sesión'),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();

      expect(find.text('No se pudo actualizar'), findsOneWidget);
      expect(find.text('Nuevo inicio de sesión'), findsOneWidget);
      final inline = tester.widget<RemoteErrorView>(
        find.byType(RemoteErrorView),
      );
      expect(inline.compact, isTrue);

      repository.fetchError = null;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(find.text('No se pudo actualizar'), findsNothing);
      expect(find.text('Nuevo inicio de sesión'), findsOneWidget);
    });

    testWidgets('sin conexión muestra el banner offline y su Reintentar '
        'recarga la lista', (tester) async {
      final repository = FakeRefreshNotificationsRepository(
        seed: refreshSeed(),
      );
      final connectivity = FakeConnectivityService(online: false);
      await _pump(tester, repository, connectivity: connectivity);

      expect(find.byType(OfflineBanner), findsOneWidget);
      expect(find.text('Sin conexión'), findsOneWidget);
      final before = repository.fetchCalls;

      connectivity.online = true;
      await tester.tap(find.bySemanticsLabel('Reintentar conexión'));
      await tester.pumpAndSettle();

      expect(repository.fetchCalls, before + 1);
      expect(find.text('Sin conexión'), findsNothing);
    });
  });

  group('QA-12 H-03: Notificaciones sin backend', () {
    Future<void> openWith(
      WidgetTester tester,
      NotificationsViewModel viewModel,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: NotificationsPage(
            viewModel: viewModel,
            connectivityService: FakeConnectivityService(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('la recarga con datos avisa con el texto del glosario', (
      tester,
    ) async {
      final repository = FakeRefreshNotificationsRepository(
        seed: refreshSeed(),
      );
      await _pump(tester, repository);
      repository.fetchError = Exception('sin red');
      await tester.fling(
        find.text('Nuevo inicio de sesión'),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();

      expect(find.text('No se pudo actualizar'), findsOneWidget);
      expect(find.text(apiNetworkErrorMessage), findsOneWidget);
    });

    testWidgets('al abrir con la lista ya cargada la recarga y, si falla, '
        'la conserva y avisa', (tester) async {
      final repository = FakeRefreshNotificationsRepository(
        seed: refreshSeed(),
      );
      final viewModel = NotificationsViewModel(repository: repository);
      addTearDown(viewModel.dispose);
      await viewModel.load();
      final before = repository.fetchCalls;
      repository.fetchError = Exception('sin red');

      await openWith(tester, viewModel);

      expect(repository.fetchCalls, before + 1);
      expect(find.text('Nuevo inicio de sesión'), findsOneWidget);
      expect(find.text('No se pudo actualizar'), findsOneWidget);
    });

    testWidgets(
      'con la lista vacía muestra el error, no «Sin notificaciones»',
      (tester) async {
        final repository = FakeRefreshNotificationsRepository();
        final viewModel = NotificationsViewModel(repository: repository);
        addTearDown(viewModel.dispose);
        await viewModel.load();
        repository.fetchError = Exception('sin red');

        await openWith(tester, viewModel);

        expect(find.text('Sin notificaciones'), findsNothing);
        expect(find.byKey(const Key('notifications-error')), findsOneWidget);
        expect(
          find.text('No se pudieron cargar tus notificaciones'),
          findsOneWidget,
        );
        // Un solo aviso de error, no el compacto además del completo.
        expect(find.text('No se pudo actualizar'), findsNothing);

        repository.fetchError = null;
        repository.items.addAll(refreshSeed());
        await tester.tap(find.text('Reintentar'));
        await tester.pumpAndSettle();
        expect(find.text('Nuevo inicio de sesión'), findsOneWidget);
        expect(find.byKey(const Key('notifications-error')), findsNothing);
      },
    );
  });
}
