import 'package:fit_track_360/features/home/presentation/app_shell_page.dart';
import 'package:fit_track_360/features/notifications/domain/app_notification.dart';
import 'package:fit_track_360/features/notifications/presentation/notifications_scope.dart';
import 'package:fit_track_360/features/notifications/presentation/notifications_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../notifications/support/fake_notifications_repository.dart';

/// QA-12 (H-02): el badge de la campana se refresca al cambiar de pestaña y
/// al volver a primer plano, con una sola consulta por evento.
class _CountingRepository extends FakeRefreshNotificationsRepository {
  _CountingRepository() : super(seed: refreshSeed());

  int unreadCountCalls = 0;

  @override
  Future<int> fetchUnreadCount() {
    unreadCountCalls++;
    return super.fetchUnreadCount();
  }
}

GoRouter _router() {
  StatefulShellBranch branch(String path) => StatefulShellBranch(
    routes: [GoRoute(path: path, builder: (context, state) => Text(path))],
  );
  return GoRouter(
    initialLocation: '/app',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShellPage(navigationShell: navigationShell),
        branches: [
          branch('/app'),
          branch('/app/entrenamientos'),
          branch('/app/comidas'),
          branch('/app/ejercicios'),
          branch('/app/progreso'),
          branch('/app/perfil'),
        ],
      ),
    ],
  );
}

Future<(NotificationsViewModel, _CountingRepository)> _pump(
  WidgetTester tester, {
  bool loadList = false,
}) async {
  final repository = _CountingRepository();
  final notifications = NotificationsViewModel(repository: repository);
  addTearDown(notifications.dispose);
  if (loadList) await notifications.load();
  final router = _router();
  addTearDown(router.dispose);
  await tester.pumpWidget(
    NotificationsScope(
      notifier: notifications,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return (notifications, repository);
}

AppNotification _newUnread() => AppNotification(
  id: 'n-nueva',
  title: 'Recordatorio de entrenamiento',
  message: 'Registra tu sesión de hoy.',
  type: AppNotificationType.reminder,
  createdAt: DateTime.now(),
);

void main() {
  testWidgets('al montar el shell se pide el conteo una vez', (tester) async {
    final (_, repository) = await _pump(tester);
    expect(repository.unreadCountCalls, 1);
  });

  testWidgets('cada cambio de pestaña refresca el badge una vez', (
    tester,
  ) async {
    final (notifications, repository) = await _pump(tester);
    expect(find.text('1'), findsOneWidget);

    repository.items.add(_newUnread());
    await tester.tap(find.text('Comidas'));
    await tester.pumpAndSettle();
    expect(repository.unreadCountCalls, 2);
    expect(notifications.unreadCount, 2);
    expect(find.text('2'), findsOneWidget);

    await tester.tap(find.text('Progreso'));
    await tester.pumpAndSettle();
    expect(repository.unreadCountCalls, 3);

    // Tocar la pestaña activa no es un cambio de pestaña.
    await tester.tap(find.text('Progreso'));
    await tester.pumpAndSettle();
    expect(repository.unreadCountCalls, 3);
  });

  testWidgets('al volver a primer plano refresca el badge una vez', (
    tester,
  ) async {
    final (notifications, repository) = await _pump(tester);
    repository.items.add(_newUnread());

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(repository.unreadCountCalls, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(repository.unreadCountCalls, 2);
    expect(notifications.unreadCount, 2);
  });

  testWidgets(
    'con la lista ya cargada, un aviso nuevo recarga la lista y sube el badge',
    (tester) async {
      final (notifications, repository) = await _pump(tester, loadList: true);
      expect(notifications.unreadCount, 1);
      final fetchesBefore = repository.fetchCalls;

      repository.items.add(_newUnread());
      await tester.tap(find.text('Entrenos'));
      await tester.pumpAndSettle();

      expect(repository.fetchCalls, fetchesBefore + 1);
      expect(notifications.unreadCount, 2);
      expect(notifications.notifications.map((n) => n.id), contains('n-nueva'));
    },
  );

  testWidgets('con la lista cargada y sin cambios no la vuelve a pedir', (
    tester,
  ) async {
    final (_, repository) = await _pump(tester, loadList: true);
    final fetchesBefore = repository.fetchCalls;
    await tester.tap(find.text('Comidas'));
    await tester.pumpAndSettle();
    expect(repository.fetchCalls, fetchesBefore);
  });
}
