import 'dart:async';
import 'dart:convert';

import 'package:fit_track_360/core/network/api_client.dart';
import 'package:fit_track_360/core/network/connectivity_service.dart';
import 'package:fit_track_360/core/session_storage.dart';
import 'package:fit_track_360/features/home/domain/steps_sensor.dart';
import 'package:fit_track_360/features/home/presentation/app_shell_page.dart';
import 'package:fit_track_360/features/home/presentation/home_shell_page.dart';
import 'package:fit_track_360/features/notifications/data/push_device_lifecycle_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../fake_dashboard.dart';

class _OnlineConnectivity implements ConnectivityService {
  final _controller = StreamController<bool>.broadcast();

  @override
  Stream<bool> get onStatusChange => _controller.stream;

  @override
  Future<bool> isOnline() async => true;
}

class _Storage implements SessionStorage {
  @override
  Future<String?> readAccessToken({bool forceRefresh = false}) async =>
      'access';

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

class _Push implements PushDeviceLifecycle {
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

http.Response _json(Object body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: {'content-type': 'application/json'},
);

http.Response _profile() => _json({
  'id': '1',
  'email': 'ana@test.com',
  'username': 'ana',
  'displayName': 'Ana',
  'createdAt': '2026-11-04T00:00:00.000Z',
});

/// Dashboard con nutrición registrada y sin sesión ni métrica.
http.Response dashboardResponse() => _json({
  'date': '2026-11-19',
  'utcOffsetMinutes': -360,
  'nutrition': {
    'mealsLogged': 2,
    'consumed': {'calories': 1280, 'proteinG': 80, 'carbsG': 120, 'fatG': 40},
    'goals': {
      'dailyCalorieGoal': 2000,
      'proteinGoalG': 150,
      'carbsGoalG': 200,
      'fatGoalG': 60,
    },
    'remaining': {'calories': 720, 'proteinG': 70, 'carbsG': 80, 'fatG': 20},
  },
  'session': null,
  'latestMetric': null,
});

/// Respuesta del dashboard según el número de llamada (desde 1).
typedef DashboardHandler = Future<http.Response> Function(int call);

/// Monta el shell real (`AppShellPage` + ramas) con Inicio en la rama 0 y
/// fakes de red, sesión, conectividad, pasos y push.
Future<void> pumpHomeShell(
  WidgetTester tester, {
  required DashboardHandler dashboard,
  Size size = const Size(400, 700),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  var dashboardCalls = 0;
  final push = _Push();
  final router = GoRouter(
    initialLocation: '/app',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => AppShellPage(
          navigationShell: navigationShell,
          pushDeviceService: push,
        ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/app',
                builder: (context, state) => HomeShellPage(
                  apiClient: ApiClient(
                    storage: _Storage(),
                    httpClient: MockClient((request) {
                      if (request.url.path.endsWith('/users/me')) {
                        return Future.value(_profile());
                      }
                      return dashboard(++dashboardCalls);
                    }),
                  ),
                  sessionStorage: _Storage(),
                  connectivityService: _OnlineConnectivity(),
                  stepsSensor: FakeStepsSensor(
                    snapshots: [const StepsSnapshot(steps: 4200)],
                  ),
                  pushDeviceService: push,
                ),
              ),
            ],
          ),
          for (final path in const [
            '/app/entrenamientos',
            '/app/comidas',
            '/app/ejercicios',
            '/app/progreso',
            '/app/perfil',
          ])
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: path,
                  builder: (context, state) => Text('vista $path'),
                ),
              ],
            ),
        ],
      ),
    ],
  );
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.pumpAndSettle();
}
