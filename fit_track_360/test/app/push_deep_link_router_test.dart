import 'package:fit_track_360/app/router.dart';
import 'package:fit_track_360/core/session_storage.dart';
import 'package:fit_track_360/features/auth/domain/auth_messages.dart';
import 'package:fit_track_360/features/auth/presentation/login_page.dart';
import 'package:fit_track_360/features/auth/presentation/splash_page.dart';
import 'package:fit_track_360/features/notifications/domain/push_deep_link.dart';
import 'package:fit_track_360/features/notifications/domain/push_message_source.dart';
import 'package:fit_track_360/features/notifications/presentation/push_notification_coordinator.dart';
import 'package:fit_track_360/features/notifications/presentation/push_notifications_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/support/fake_auth_service.dart';

class _TokenStorage implements SessionStorage {
  _TokenStorage(this.accessToken);

  String? accessToken;

  @override
  Future<String?> readAccessToken({bool forceRefresh = false}) async =>
      accessToken;

  @override
  Future<String?> readRefreshToken() async => null;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {}

  @override
  Future<void> clear() async => accessToken = null;
}

class _Source implements PushMessageSource {
  _Source({this.initial});

  final PushPayload? initial;

  @override
  Stream<PushPayload> get onForegroundMessage => const Stream.empty();

  @override
  Stream<PushPayload> get onMessageOpenedApp => const Stream.empty();

  @override
  Future<PushPayload?> getInitialMessage() async => initial;
}

class _SplashNavigator implements DeepLinkNavigator {
  @override
  String get currentLocation => '/splash';

  @override
  void go(String location) {}
}

class _Inbox implements PushInboxSync {
  final marked = <String>[];

  @override
  Future<void> markReadFromPush(String id) async => marked.add(id);

  @override
  Future<void> refreshFromPush() async {}
}

void _useStorage(String? token) {
  final previous = appSessionStorage;
  appSessionStorage = _TokenStorage(token);
  addTearDown(() => appSessionStorage = previous);
}

void main() {
  test('toda ruta de la whitelist existe en el router real', () {
    final router = GoRouter(routes: buildAppRoutes());
    addTearDown(router.dispose);

    final routes = {
      ...pushWhitelistedRoutes,
      ...pushRouteAliases.values,
      for (final parent in pushDetailParents) '$parent/abc-123',
    };
    for (final route in routes) {
      final match = router.configuration.findMatch(Uri.parse(route));
      expect(match.isNotEmpty, isTrue, reason: route);
      expect(match.uri.path, route, reason: route);
    }
  });

  testWidgets('deep-link a ruta privada sin sesión termina en login', (
    tester,
  ) async {
    _useStorage(null);
    final router = GoRouter(
      initialLocation: '/login',
      redirect: (context, state) => resolveAppSessionRedirect(state),
      routes: [
        GoRoute(path: '/login', builder: (_, _) => const Text('LOGIN')),
        GoRoute(path: '/app/progreso', builder: (_, _) => const Text('PROG')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    router.go(
      resolvePushTargetRoute(const PushPayload(targetRoute: '/app/progreso')),
    );
    await tester.pumpAndSettle();

    expect(find.text('LOGIN'), findsOneWidget);
    expect(find.text('PROG'), findsNothing);
  });

  Future<(GoRouter, PushNotificationCoordinator, _Inbox)> pumpColdStart(
    WidgetTester tester, {
    required String? token,
  }) async {
    _useStorage(token);
    final router = GoRouter(
      initialLocation: '/splash',
      redirect: (context, state) => resolveAppSessionRedirect(state),
      routes: [
        GoRoute(path: '/splash', builder: (_, _) => const SplashPage()),
        GoRoute(path: '/login', builder: (_, _) => const Text('LOGIN')),
        GoRoute(path: '/app', builder: (_, _) => const Text('HOME')),
        GoRoute(
          path: '/app/progreso',
          builder: (_, _) => const Text('PROGRESO'),
        ),
      ],
    );
    addTearDown(router.dispose);
    final inbox = _Inbox();
    final coordinator = PushNotificationCoordinator(
      source: _Source(
        initial: const PushPayload(
          notificationId: 'n-1',
          targetRoute: '/app/progreso',
        ),
      ),
      navigator: GoRouterDeepLinkNavigator(router),
      inbox: inbox,
      hasSession: () async => token != null,
    );
    addTearDown(coordinator.dispose);
    // Antes de la primera ruta: el coordinador solo guarda el destino.
    await coordinator.start();

    await tester.pumpWidget(
      PushNotificationsScope(
        coordinator: coordinator,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    return (router, coordinator, inbox);
  }

  testWidgets('arranque en frío con sesión: el splash abre el destino', (
    tester,
  ) async {
    final (_, coordinator, inbox) = await pumpColdStart(tester, token: 'id');

    expect(find.text('PROGRESO'), findsOneWidget);
    expect(inbox.marked, ['n-1']);
    expect(coordinator.pending, isNull);
  });

  testWidgets('arranque en frío sin sesión: va a login y guarda el destino', (
    tester,
  ) async {
    final (_, coordinator, inbox) = await pumpColdStart(tester, token: null);

    expect(find.text('LOGIN'), findsOneWidget);
    expect(coordinator.pending?.route, '/app/progreso');
    expect(inbox.marked, isEmpty);
  });

  testWidgets('tras login exitoso entra al destino pendiente del push', (
    tester,
  ) async {
    final inbox = _Inbox();
    final coordinator = PushNotificationCoordinator(
      source: _Source(
        initial: const PushPayload(
          notificationId: 'n-7',
          targetRoute: '/app/nutricion',
        ),
      ),
      navigator: _SplashNavigator(),
      inbox: inbox,
      hasSession: () async => false,
    );
    addTearDown(coordinator.dispose);
    await coordinator.start();
    expect(coordinator.pending?.route, '/app/comidas');

    final router = GoRouter(
      initialLocation: '/login',
      routes: [
        GoRoute(
          path: '/login',
          builder: (_, _) => LoginPage(authService: FakeAuthService()),
        ),
        GoRoute(path: '/app', builder: (_, _) => const Text('HOME')),
        GoRoute(path: '/app/comidas', builder: (_, _) => const Text('COMIDAS')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      PushNotificationsScope(
        coordinator: coordinator,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'ana@example.com');
    await tester.enterText(fields.at(1), 'Secreta123!');
    final cta = find.text(AuthMessages.loginSubmit);
    await tester.ensureVisible(cta);
    await tester.pumpAndSettle();
    await tester.tap(cta);
    await tester.pumpAndSettle();

    expect(find.text('COMIDAS'), findsOneWidget);
    expect(inbox.marked, ['n-7']);
    expect(coordinator.pending, isNull);
  });
}
