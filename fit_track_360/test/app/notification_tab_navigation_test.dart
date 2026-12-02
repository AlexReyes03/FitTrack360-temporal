import 'package:fit_track_360/app/router.dart';
import 'package:fit_track_360/core/session_storage.dart';
import 'package:fit_track_360/features/notifications/domain/app_notification.dart';
import 'package:fit_track_360/features/notifications/domain/internal_route_navigation.dart';
import 'package:fit_track_360/features/notifications/domain/push_deep_link.dart';
import 'package:fit_track_360/features/notifications/presentation/notifications_page.dart';
import 'package:fit_track_360/features/notifications/presentation/notifications_scope.dart';
import 'package:fit_track_360/features/notifications/domain/push_message_source.dart';
import 'package:fit_track_360/features/notifications/presentation/notifications_view_model.dart';
import 'package:fit_track_360/features/notifications/presentation/push_notification_coordinator.dart';
import 'package:fit_track_360/features/notifications/presentation/push_notifications_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _TokenStorage implements SessionStorage {
  @override
  Future<String?> readAccessToken({bool forceRefresh = false}) async => 'token';

  @override
  Future<String?> readRefreshToken() async => null;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {}

  @override
  Future<void> clear() async {}
}

class _NoMessages implements PushMessageSource {
  @override
  Stream<PushPayload> get onForegroundMessage => const Stream.empty();

  @override
  Stream<PushPayload> get onMessageOpenedApp => const Stream.empty();

  @override
  Future<PushPayload?> getInitialMessage() async => null;
}

Iterable<String> _paths(
  Iterable<RouteBase> routes, [
  String parent = '',
]) sync* {
  for (final route in routes) {
    if (route is GoRoute) {
      final path = route.path.startsWith('/')
          ? route.path
          : '$parent/${route.path}';
      yield path;
      yield* _paths(route.routes, path);
    }
  }
}

/// Avanza frames sin esperar a que se asienten las pantallas reales, que
/// intentan cargar datos del API.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  final shell = buildAppRoutes().whereType<StatefulShellRoute>().single;

  test('appShellTabRoutes coincide con las ramas del router', () {
    expect(
      shell.branches.map((b) => (b.routes.single as GoRoute).path).toList(),
      appShellTabRoutes,
    );
  });

  test('toda ruta del shell es «tab» y toda ruta fuera de él es «stacked»', () {
    final shellPaths = _paths(shell.branches.expand((b) => b.routes)).toSet();
    final outsidePaths = _paths(buildAppRoutes().whereType<GoRoute>())
        .where((path) => path.startsWith('/app'))
        .toSet();

    expect(shellPaths, {...appShellTabRoutes, ...appShellNestedRoutes});
    for (final path in shellPaths) {
      final concrete = path.replaceAll(':id', 'x-1');
      expect(internalRouteKind(concrete), InternalRouteKind.tab, reason: path);
    }
    for (final path in outsidePaths) {
      final concrete = path.replaceAll(':id', 'x-1');
      expect(
        internalRouteKind(concrete),
        InternalRouteKind.stacked,
        reason: path,
      );
    }
  });

  group('QA-09: tocar una notificación con el router real y el shell', () {
    late SessionStorage previousStorage;

    setUp(() {
      previousStorage = appSessionStorage;
      appSessionStorage = _TokenStorage();
    });

    tearDown(() => appSessionStorage = previousStorage);

    Future<(GoRouter, NotificationsViewModel)> openFromBell(
      WidgetTester tester,
      String targetRoute,
    ) async {
      final notifications = NotificationsViewModel(
        initialNotifications: [
          AppNotification(
            id: 'n-login',
            title: 'Nuevo inicio de sesión detectado',
            message: 'Se inició sesión en otro dispositivo.',
            type: AppNotificationType.newLogin,
            createdAt: DateTime.now(),
            targetRoute: targetRoute,
          ),
        ],
      );
      addTearDown(notifications.dispose);
      final router = GoRouter(
        initialLocation: '/app',
        redirect: (context, state) => resolveAppSessionRedirect(state),
        routes: buildAppRoutes(),
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        NotificationsScope(
          notifier: notifications,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await _settle(tester);

      // Campana del header del shell (misma acción que en Inicio).
      await tester.tap(find.bySemanticsLabel('Notificaciones').first);
      await _settle(tester);
      expect(find.byType(NotificationsPage), findsOneWidget);

      await tester.tap(find.text('Nuevo inicio de sesión detectado'));
      await _settle(tester);
      return (router, notifications);
    }

    String location(GoRouter router) =>
        router.routerDelegate.currentConfiguration.last.matchedLocation;

    for (final route in [
      ...pushWhitelistedRoutes,
      '/app/entrenamientos/s-1',
      '/app/ejercicios/e-1',
      '/app/rutinas/r-1',
    ]) {
      testWidgets('destino $route: marca leída y navega sin reventar', (
        tester,
      ) async {
        final (router, notifications) = await openFromBell(tester, route);

        expect(tester.takeException(), isNull);
        expect(notifications.unreadCount, 0);
        expect(location(router), route);
        if (internalRouteKind(route) == InternalRouteKind.tab) {
          // Cambió de rama: Notificaciones ya no queda en la pila.
          expect(find.byType(NotificationsPage), findsNothing);
        }
      });
    }
    testWidgets(
      'push abierto con Notificaciones encima del shell va a la pestaña con go',
      (tester) async {
        final notifications = NotificationsViewModel(initialNotifications: []);
        addTearDown(notifications.dispose);
        final router = GoRouter(
          initialLocation: '/app',
          redirect: (context, state) => resolveAppSessionRedirect(state),
          routes: buildAppRoutes(),
        );
        addTearDown(router.dispose);
        final coordinator = PushNotificationCoordinator(
          source: _NoMessages(),
          navigator: GoRouterDeepLinkNavigator(router),
          inbox: notifications,
          hasSession: () async => true,
        );
        addTearDown(coordinator.dispose);

        await tester.pumpWidget(
          NotificationsScope(
            notifier: notifications,
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await _settle(tester);
        await tester.tap(find.bySemanticsLabel('Notificaciones').first);
        await _settle(tester);

        await coordinator.openPayload(
          const PushPayload(notificationId: 'n-1', targetRoute: '/app/perfil'),
        );
        await _settle(tester);

        expect(tester.takeException(), isNull);
        expect(location(router), '/app/perfil');
        expect(find.byType(NotificationsPage), findsNothing);
      },
    );
  });
}
