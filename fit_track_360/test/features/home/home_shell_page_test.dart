import 'dart:async';
import 'dart:convert';

import 'package:fit_track_360/features/auth/data/auth_api.dart';
import 'package:fit_track_360/core/network/api_client.dart';
import 'package:fit_track_360/core/network/connectivity_service.dart';
import 'package:fit_track_360/core/notifications/fcm_messaging_gateway.dart';
import 'package:fit_track_360/core/notifications/reminder_service.dart';
import 'package:fit_track_360/core/session_storage.dart';
import 'package:fit_track_360/core/widgets/offline_banner.dart';
import 'package:fit_track_360/core/widgets/remote_state_views.dart';
import 'package:fit_track_360/design_system/tokens/app_colors.dart';
import 'package:fit_track_360/features/home/domain/steps_sensor.dart';
import 'package:fit_track_360/features/home/presentation/app_shell_page.dart';
import 'package:fit_track_360/features/home/presentation/home_shell_page.dart';
import 'package:fit_track_360/features/home/presentation/widgets/glass_bottom_nav_bar.dart';
import 'package:fit_track_360/features/notifications/data/device_token_api.dart';
import 'package:fit_track_360/features/notifications/data/push_device_lifecycle_service.dart';
import 'package:fit_track_360/features/notifications/presentation/notifications_scope.dart';
import 'package:fit_track_360/features/notifications/presentation/notifications_view_model.dart';
import 'package:fit_track_360/features/notifications/presentation/push_device_scope.dart';
import 'package:fit_track_360/features/settings/presentation/profile_page.dart';
import 'package:fit_track_360/features/settings/domain/utc_offset_repository.dart';
import 'package:fit_track_360/features/settings/domain/utc_offset_sync.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../settings/fakes.dart' as settings_fakes;
import 'fake_dashboard.dart';
import '../notifications/support/fake_notifications_repository.dart';

class FakeConnectivityService implements ConnectivityService {
  FakeConnectivityService({required this.online});

  bool online;
  final _controller = StreamController<bool>.broadcast();

  void emit(bool value) {
    online = value;
    _controller.add(value);
  }

  @override
  Stream<bool> get onStatusChange => _controller.stream;

  @override
  Future<bool> isOnline() async => online;
}

class FakeSessionStorage implements SessionStorage {
  String? accessToken = 'access';
  String? refreshToken;

  @override
  Future<String?> readAccessToken({bool forceRefresh = false}) async =>
      accessToken;

  @override
  Future<String?> readRefreshToken() async => refreshToken;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    this.accessToken = accessToken;
    this.refreshToken = refreshToken;
  }

  @override
  Future<void> clear() async {
    accessToken = null;
    refreshToken = null;
  }
}

class _FakePushDeviceLifecycle implements PushDeviceLifecycle {
  final syncCalls =
      <({bool notificationsEnabled, bool requestPermissionIfNeeded})>[];
  int revokeCalls = 0;
  int disposeCalls = 0;
  Object? syncError;
  Object? revokeError;

  @override
  Future<void> syncForActiveSession({
    required bool notificationsEnabled,
    bool requestPermissionIfNeeded = false,
  }) async {
    syncCalls.add((
      notificationsEnabled: notificationsEnabled,
      requestPermissionIfNeeded: requestPermissionIfNeeded,
    ));
    if (syncError != null) throw syncError!;
  }

  @override
  Future<void> deactivateAndRevoke() async {
    revokeCalls++;
    if (revokeError != null) throw revokeError!;
  }

  @override
  Future<void> dispose() async {
    disposeCalls++;
  }
}

class _FakeFcmGateway implements FcmMessagingGateway {
  _FakeFcmGateway({this.token = 'tok-initial'});

  String? token;
  final _refreshController = StreamController<String>.broadcast();

  bool get hasRefreshListener => _refreshController.hasListener;

  void emitRefresh(String nextToken) {
    token = nextToken;
    _refreshController.add(nextToken);
  }

  Future<void> close() => _refreshController.close();

  @override
  bool get isSupported => true;

  @override
  String? get platformName => 'android';

  @override
  Future<FcmAuthorizationStatus> getNotificationSettings() async =>
      FcmAuthorizationStatus.authorized;

  @override
  Future<FcmAuthorizationStatus> requestPermission() async =>
      FcmAuthorizationStatus.authorized;

  @override
  Future<String?> getToken() async => token;

  @override
  Stream<String> get onTokenRefresh => _refreshController.stream;

  @override
  Future<void> deleteToken() async {}
}

class _FakeDeviceTokenClient implements DeviceTokenClient {
  final registered = <({String token, String platform})>[];
  final revoked = <String>[];

  @override
  Future<void> registerDeviceToken({
    required String token,
    required String platform,
  }) async {
    registered.add((token: token, platform: platform));
  }

  @override
  Future<void> revokeDeviceToken({required String token}) async {
    revoked.add(token);
  }
}

http.Response _profile({bool? notificationsEnabled, int? utcOffsetMinutes}) =>
    http.Response.bytes(
      utf8.encode(
        jsonEncode({
          'id': '1',
          'email': 'ana@test.com',
          'username': 'ana',
          'displayName': 'Ana',
          'createdAt': '2026-11-04T00:00:00.000Z',
          if (notificationsEnabled != null || utcOffsetMinutes != null)
            'preferences': {
              'weightUnit': 'kg',
              'distanceUnit': 'km',
              'restSeconds': 90,
              'notificationsEnabled': notificationsEnabled ?? false,
              'biometricEnabled': false,
              'utcOffsetMinutes': utcOffsetMinutes,
            },
        }),
      ),
      200,
    );

/// Simula el `timeZoneOffset` del dispositivo (A-13).
class _ZonedNow implements DateTime {
  _ZonedNow(this.offset);

  Duration offset;

  @override
  Duration get timeZoneOffset => offset;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeUtcOffsetRepository implements UtcOffsetRepository {
  final saved = <int>[];

  @override
  Future<void> saveUtcOffset(int utcOffsetMinutes) async {
    saved.add(utcOffsetMinutes);
  }
}

http.Response _dashboardEmpty() => _dashboard();

http.Response _dashboard({int mealsLogged = 0, int calories = 0}) =>
    http.Response.bytes(
      utf8.encode(
        jsonEncode({
          'date': '2026-11-19',
          'utcOffsetMinutes': -360,
          'nutrition': {
            'mealsLogged': mealsLogged,
            'consumed': {
              'calories': calories,
              'proteinG': 0,
              'carbsG': 0,
              'fatG': 0,
            },
            'goals': {
              'dailyCalorieGoal': 2000,
              'proteinGoalG': 150,
              'carbsGoalG': 200,
              'fatGoalG': 60,
            },
            'remaining': {
              'calories': 2000,
              'proteinG': 150,
              'carbsG': 200,
              'fatG': 60,
            },
          },
          'session': null,
          'latestMetric': null,
        }),
      ),
      200,
      headers: {'content-type': 'application/json'},
    );

Future<http.Response> _route(http.Request request) async {
  final path = request.url.path;
  if (path.endsWith('/users/me')) return _profile();
  if (path.contains('/dashboard/today')) return _dashboardEmpty();
  return http.Response('not found', 404);
}

Future<GoRouter> _pumpShell(
  WidgetTester tester, {
  required FakeConnectivityService connectivity,
  required FakeSessionStorage storage,
  required http.Client client,
  StepsSensor? stepsSensor,
  PushDeviceLifecycle? pushDeviceService,
  UtcOffsetSync? utcOffsetSync,
  void Function()? onLoginNavigation,
  NotificationsViewModel? notifications,
  ReminderService? reminderService,
  DateTime Function()? clock,
}) async {
  final router = GoRouter(
    initialLocation: '/app',
    redirect: (context, state) {
      if (state.uri.path == '/login') onLoginNavigation?.call();
      return null;
    },
    routes: [
      GoRoute(
        path: '/app',
        builder: (context, state) => HomeShellPage(
          apiClient: ApiClient(storage: storage, httpClient: client),
          sessionStorage: storage,
          connectivityService: connectivity,
          stepsSensor:
              stepsSensor ??
              FakeStepsSensor(snapshots: [StepsSnapshot.unavailableDevice]),
          pushDeviceService: pushDeviceService,
          utcOffsetSync: utcOffsetSync,
          reminderService: reminderService,
          clock: clock,
        ),
      ),
      GoRoute(
        path: '/app/entrenamientos',
        builder: (context, state) => const Text('Pantalla entrenamientos'),
      ),
      GoRoute(
        path: '/app/comidas',
        builder: (context, state) => const Text('Pantalla comidas'),
      ),
      GoRoute(
        path: '/app/foto',
        builder: (context, state) => const Text('Pantalla foto'),
      ),
      GoRoute(
        path: '/app/ejercicios',
        builder: (context, state) => const Text('Pantalla ejercicios'),
      ),
      GoRoute(
        path: '/app/progreso',
        builder: (context, state) => const Text('Pantalla progreso'),
      ),
      GoRoute(
        path: '/app/tracker',
        builder: (context, state) =>
            Text('Pantalla tracker ${state.extra ?? 'sin ejercicio'}'),
      ),
      GoRoute(
        path: '/app/rutinas',
        builder: (context, state) => const Text('Pantalla rutinas'),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const Text('Pantalla login'),
      ),
    ],
  );
  final app = MaterialApp.router(routerConfig: router);
  await tester.pumpWidget(
    notifications == null
        ? app
        : NotificationsScope(notifier: notifications, child: app),
  );
  return router;
}

void main() {
  late FakeSessionStorage storage;

  setUp(() => storage = FakeSessionStorage());

  testWidgets('con red no muestra el banner y carga el perfil', (tester) async {
    await _pumpShell(
      tester,
      connectivity: FakeConnectivityService(online: true),
      storage: storage,
      client: MockClient(_route),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sin conexión'), findsNothing);
    expect(find.text('Hola, Ana'), findsOneWidget);
    expect(find.text('Nutrición de hoy'), findsOneWidget);
  });

  testWidgets('sin red muestra el banner y conserva la sesion', (tester) async {
    await _pumpShell(
      tester,
      connectivity: FakeConnectivityService(online: false),
      storage: storage,
      client: MockClient((_) async => throw http.ClientException('sin red')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sin conexión'), findsOneWidget);
    expect(find.text('Te damos la bienvenida'), findsOneWidget);
    expect(storage.accessToken, 'access');
    expect(find.text('Pantalla login'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'sin red el banner convive con los estados comunes de cada bloque',
    (tester) async {
      await _pumpShell(
        tester,
        connectivity: FakeConnectivityService(online: false),
        storage: storage,
        client: MockClient((_) async => throw http.ClientException('sin red')),
        stepsSensor: FakeStepsSensor(
          snapshots: [const StepsSnapshot(steps: 1)],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(OfflineBanner), findsOneWidget);
      // Los bloques remotos fallan con la vista común de UX-03, no con
      // estados propios ni spinners sueltos.
      expect(find.byType(RemoteErrorView), findsNWidgets(3));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Entrenar'), findsOneWidget);
    },
  );

  testWidgets('al recuperar la red quita el banner y recarga el perfil', (
    tester,
  ) async {
    var offline = true;
    final connectivity = FakeConnectivityService(online: false);
    await _pumpShell(
      tester,
      connectivity: connectivity,
      storage: storage,
      client: MockClient((request) async {
        if (offline) throw http.ClientException('sin red');
        return _route(request);
      }),
    );
    await tester.pumpAndSettle();
    expect(find.text('Te damos la bienvenida'), findsOneWidget);

    offline = false;
    connectivity.emit(true);
    await tester.pumpAndSettle();

    expect(find.text('Sin conexión'), findsNothing);
    expect(find.text('Hola, Ana'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Reintentar sin red vuelve a pedir el perfil sin tumbar la app', (
    tester,
  ) async {
    var requests = 0;
    await _pumpShell(
      tester,
      connectivity: FakeConnectivityService(online: false),
      storage: storage,
      client: MockClient((_) async {
        requests++;
        throw http.ClientException('sin red');
      }),
    );
    await tester.pumpAndSettle();
    // Perfil + dashboard en el arranque.
    expect(requests, 2);

    await tester.tap(find.text('Reintentar').first);
    await tester.pumpAndSettle();

    // Reintento pide de nuevo perfil + dashboard.
    expect(requests, 4);
    expect(find.text('Sin conexión'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no lanza dos cargas de perfil simultaneas', (tester) async {
    var profileRequests = 0;
    final pending = Completer<http.Response>();
    final connectivity = FakeConnectivityService(online: true);
    await _pumpShell(
      tester,
      connectivity: connectivity,
      storage: storage,
      client: MockClient((request) {
        if (request.url.path.endsWith('/users/me')) {
          profileRequests++;
          return pending.future;
        }
        return Future.value(_dashboardEmpty());
      }),
    );
    await tester.pump();
    expect(profileRequests, 1);

    connectivity.emit(true);
    await tester.pump();
    expect(profileRequests, 1);

    pending.complete(_profile());
    await tester.pumpAndSettle();
    expect(find.text('Hola, Ana'), findsOneWidget);
  });

  testWidgets('sesion expirada sigue mandando a login', (tester) async {
    await _pumpShell(
      tester,
      connectivity: FakeConnectivityService(online: true),
      storage: storage,
      client: MockClient((_) async => http.Response('{}', 401)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pantalla login'), findsOneWidget);
    expect(storage.accessToken, isNull);
  });

  testWidgets('sesion expirada navega a login una sola vez', (tester) async {
    var loginNavigations = 0;
    await _pumpShell(
      tester,
      connectivity: FakeConnectivityService(online: true),
      storage: storage,
      client: MockClient((_) async => http.Response('{}', 401)),
      onLoginNavigation: () => loginNavigations++,
    );
    await tester.pumpAndSettle();

    expect(find.text('Pantalla login'), findsOneWidget);
    expect(loginNavigations, 1);
  });

  testWidgets(
    'sin permiso previo explica y pide los pasos solo al tocar la acción',
    (tester) async {
      final sensor = FakeStepsSensor(
        readyWithoutPrompt: false,
        snapshots: [const StepsSnapshot(steps: 4321)],
      );
      await _pumpShell(
        tester,
        connectivity: FakeConnectivityService(online: true),
        storage: storage,
        client: MockClient(_route),
        stepsSensor: sensor,
      );
      await tester.pumpAndSettle();

      expect(sensor.watchCalls, 0);
      expect(find.textContaining('sensor de actividad física'), findsOneWidget);

      await tester.ensureVisible(find.text('Mostrar mis pasos'));
      await tester.tap(find.text('Mostrar mis pasos'));
      await tester.pumpAndSettle();

      expect(sensor.watchCalls, 1);
      expect(find.text('4,321'), findsOneWidget);
      expect(find.text('Mostrar mis pasos'), findsNothing);
    },
  );

  testWidgets('tras negar el permiso ofrece Reintentar y Ajustes', (
    tester,
  ) async {
    final sensor = FakeStepsSensor(
      snapshots: [
        const StepsSnapshot.unavailableFor(StepsUnavailableReason.blocked),
      ],
    );
    await _pumpShell(
      tester,
      connectivity: FakeConnectivityService(online: true),
      storage: storage,
      client: MockClient(_route),
      stepsSensor: sensor,
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining(
        'Puedes activarlo después desde los ajustes del teléfono',
      ),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('Abrir ajustes'));
    await tester.tap(find.text('Abrir ajustes'));
    await tester.pumpAndSettle();
    expect(sensor.settingsOpened, 1);

    sensor.snapshots = [const StepsSnapshot(steps: 77)];
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();

    expect(sensor.watchCalls, 2);
    expect(find.text('77'), findsOneWidget);
  });

  testWidgets('muestra estados empty del dashboard con datos vacíos', (
    tester,
  ) async {
    await _pumpShell(
      tester,
      connectivity: FakeConnectivityService(online: true),
      storage: storage,
      client: MockClient(_route),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Aún no registras comidas hoy'), findsOneWidget);
    expect(
      find.textContaining('Aún no tienes sesiones registradas'),
      findsOneWidget,
    );
    expect(find.text('No disponible'), findsOneWidget);
  });

  for (final (label, path, page) in [
    ('Registrar comida', '/app/comidas', 'Pantalla comidas'),
    ('Iniciar entrenamiento', '/app/entrenamientos', 'Pantalla entrenamientos'),
    ('Registrar peso', '/app/progreso', 'Pantalla progreso'),
  ]) {
    testWidgets('el estado vacío «$label» navega a $path', (tester) async {
      await _pumpShell(
        tester,
        connectivity: FakeConnectivityService(online: true),
        storage: storage,
        client: MockClient(_route),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();

      expect(find.text(page), findsOneWidget);
    });
  }

  for (final (label, path, page) in [
    ('Entrenar', '/app/entrenamientos', 'Pantalla entrenamientos'),
    ('Comida', '/app/comidas', 'Pantalla comidas'),
    ('Foto de progreso', '/app/foto', 'Pantalla foto'),
  ]) {
    testWidgets('el acceso rápido $label navega a $path', (tester) async {
      await _pumpShell(
        tester,
        connectivity: FakeConnectivityService(online: true),
        storage: storage,
        client: MockClient(_route),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(label));
      await tester.pumpAndSettle();

      expect(find.text(page), findsOneWidget);
    });
  }

  for (final (label, page) in [
    ('Entrenar ahora', 'Pantalla tracker sin ejercicio'),
    ('Rutinas', 'Pantalla rutinas'),
  ]) {
    testWidgets('la tarjeta $label abre su pantalla', (tester) async {
      await _pumpShell(
        tester,
        connectivity: FakeConnectivityService(online: true),
        storage: storage,
        client: MockClient(_route),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();

      expect(find.text(page), findsOneWidget);
    });
  }

  testWidgets('ninguna tarjeta dice «Próximamente» ni «Tracker diario»', (
    tester,
  ) async {
    await _pumpShell(
      tester,
      connectivity: FakeConnectivityService(online: true),
      storage: storage,
      client: MockClient(_route),
    );
    await tester.pumpAndSettle();

    expect(find.text('Próximamente'), findsNothing);
    expect(find.text('Tracker diario'), findsNothing);
  });

  testWidgets('mantiene los accesos mientras el dashboard carga', (
    tester,
  ) async {
    final pending = Completer<http.Response>();
    await _pumpShell(
      tester,
      connectivity: FakeConnectivityService(online: true),
      storage: storage,
      client: MockClient((request) {
        if (request.url.path.endsWith('/users/me')) {
          return Future.value(_profile());
        }
        return pending.future;
      }),
      stepsSensor: FakeStepsSensor(snapshots: [const StepsSnapshot(steps: 1)]),
    );
    await tester.pump();

    expect(find.text('Entrenar'), findsOneWidget);
    expect(find.text('Comida'), findsOneWidget);
    expect(find.text('Foto de progreso'), findsOneWidget);
    expect(find.text('Reintentar'), findsNothing);

    pending.complete(_dashboardEmpty());
    await tester.pumpAndSettle();
  });

  testWidgets('un error HTTP no se muestra como falta de conexión', (
    tester,
  ) async {
    await _pumpShell(
      tester,
      connectivity: FakeConnectivityService(online: true),
      storage: storage,
      client: MockClient((request) async {
        if (request.url.path.endsWith('/users/me')) return _profile();
        return http.Response('{}', 500);
      }),
      stepsSensor: FakeStepsSensor(snapshots: [const StepsSnapshot(steps: 1)]),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sin conexión'), findsNothing);
    // QA-16 (N-03): los tres bloques remotos usan el texto del glosario para
    // un 500, no el de falta de conexión.
    expect(find.text(apiUnavailableMessage), findsNWidgets(3));
    expect(find.text(apiNetworkErrorMessage), findsNothing);
    expect(find.text('Reintentar'), findsNWidgets(3));

    await tester.ensureVisible(find.text('Entrenar'));
    await tester.tap(find.text('Entrenar'));
    await tester.pumpAndSettle();
    expect(find.text('Pantalla entrenamientos'), findsOneWidget);
  });

  testWidgets('Reintentar un bloque recupera sus datos', (tester) async {
    var dashboardCalls = 0;
    await _pumpShell(
      tester,
      connectivity: FakeConnectivityService(online: true),
      storage: storage,
      client: MockClient((request) async {
        if (request.url.path.endsWith('/users/me')) return _profile();
        dashboardCalls++;
        return dashboardCalls == 1
            ? http.Response('{}', 500)
            : _dashboardEmpty();
      }),
    );
    await tester.pumpAndSettle();
    expect(find.text(apiUnavailableMessage), findsNWidgets(3));

    await tester.ensureVisible(find.text('Reintentar').first);
    await tester.tap(find.text('Reintentar').first);
    await tester.pumpAndSettle();

    expect(find.text(apiUnavailableMessage), findsNothing);
    expect(find.textContaining('Aún no registras comidas hoy'), findsOneWidget);
    expect(dashboardCalls, 2);
  });

  group('desfase UTC en la configuración (AUD-10, A-13)', () {
    testWidgets(
      'al cargar el perfil sin desfase guardado envía el del dispositivo',
      (tester) async {
        final repository = _FakeUtcOffsetRepository();
        await _pumpShell(
          tester,
          connectivity: FakeConnectivityService(online: true),
          storage: storage,
          client: MockClient(_route),
          utcOffsetSync: UtcOffsetSync(
            repository: repository,
            now: () => _ZonedNow(const Duration(hours: -6)),
          ),
        );
        await tester.pumpAndSettle();

        expect(repository.saved, [-360]);
      },
    );

    testWidgets(
      'si el perfil ya tiene el desfase actual no envía nada y al volver de otra zona sí',
      (tester) async {
        final repository = _FakeUtcOffsetRepository();
        final now = _ZonedNow(const Duration(hours: -6));
        await _pumpShell(
          tester,
          connectivity: FakeConnectivityService(online: true),
          storage: storage,
          client: MockClient((request) async {
            if (request.url.path.endsWith('/users/me')) {
              return _profile(utcOffsetMinutes: -360);
            }
            return _dashboardEmpty();
          }),
          utcOffsetSync: UtcOffsetSync(repository: repository, now: () => now),
        );
        await tester.pumpAndSettle();
        expect(repository.saved, isEmpty);

        // Viaje: la app vuelve a primer plano en UTC+9.
        now.offset = const Duration(hours: 9);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        expect(repository.saved, [540]);
      },
    );
  });

  testWidgets('deslizar hacia abajo recarga perfil y dashboard', (
    tester,
  ) async {
    var profileCalls = 0;
    var dashboardCalls = 0;
    await _pumpShell(
      tester,
      connectivity: FakeConnectivityService(online: true),
      storage: storage,
      client: MockClient((request) async {
        if (request.url.path.endsWith('/users/me')) {
          // Solo las lecturas: el PATCH del desfase UTC (A-13) no recarga.
          if (request.method == 'GET') profileCalls++;
          return _profile();
        }
        dashboardCalls++;
        return dashboardCalls == 1
            ? _dashboardEmpty()
            : _dashboard(mealsLogged: 1, calories: 1234);
      }),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Aún no registras comidas hoy'), findsOneWidget);

    final indicator = tester.widget<RefreshIndicator>(
      find.byType(RefreshIndicator),
    );
    expect(indicator.color, AppColors.accentWhite);
    expect(indicator.backgroundColor, AppColors.bgMid);

    await tester.fling(
      find.text('Nutrición de hoy'),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();

    expect(dashboardCalls, 2);
    expect(profileCalls, 2);
    expect(find.text('1,234'), findsOneWidget);
  });

  testWidgets('QA-12 H-02: deslizar hacia abajo también refresca el badge', (
    tester,
  ) async {
    final repository = _CountingNotificationsRepository();
    final notifications = NotificationsViewModel(repository: repository);
    addTearDown(notifications.dispose);
    await _pumpShell(
      tester,
      connectivity: FakeConnectivityService(online: true),
      storage: storage,
      notifications: notifications,
      client: MockClient((request) async {
        if (request.url.path.endsWith('/users/me')) return _profile();
        return _dashboardEmpty();
      }),
    );
    await tester.pumpAndSettle();
    expect(repository.unreadCountCalls, 0);

    await tester.fling(
      find.text('Nutrición de hoy'),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();

    expect(repository.unreadCountCalls, 1);
    expect(notifications.unreadCount, 1);
  });

  testWidgets('no desborda en una pantalla estrecha', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await _pumpShell(
      tester,
      connectivity: FakeConnectivityService(online: true),
      storage: storage,
      client: MockClient(_route),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Entrenar'), findsOneWidget);
  });

  testWidgets('al volver a la pestaña Inicio recarga el dashboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var dashboardCalls = 0;
    var mealsLogged = 0;
    final push = _FakePushDeviceLifecycle();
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
                      storage: storage,
                      httpClient: MockClient((request) async {
                        if (request.url.path.endsWith('/users/me')) {
                          return _profile();
                        }
                        dashboardCalls++;
                        return _dashboard(
                          mealsLogged: mealsLogged,
                          calories: mealsLogged * 640,
                        );
                      }),
                    ),
                    sessionStorage: storage,
                    connectivityService: FakeConnectivityService(online: true),
                    stepsSensor: FakeStepsSensor(
                      snapshots: [StepsSnapshot.unavailableDevice],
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
    expect(dashboardCalls, 1);
    expect(find.textContaining('Aún no registras comidas hoy'), findsOneWidget);

    Finder tab(String label) => find.descendant(
      of: find.byType(GlassBottomNavBar),
      matching: find.text(label),
    );

    // El usuario registra una comida en otra pestaña.
    await tester.tap(tab('Comidas'));
    await tester.pumpAndSettle();
    expect(dashboardCalls, 1);
    mealsLogged = 1;

    await tester.tap(tab('Inicio'));
    await tester.pumpAndSettle();

    expect(dashboardCalls, 2);
    expect(find.text('640'), findsOneWidget);
    // Refrescar no vuelve a sincronizar FCM: eso es de Perfil.
    expect(push.syncCalls, hasLength(1));
    expect(find.textContaining('Aún no registras comidas hoy'), findsNothing);

    // Tocar Inicio estando ya en Inicio no dispara otra recarga.
    await tester.tap(tab('Inicio'));
    await tester.pumpAndSettle();
    expect(dashboardCalls, 2);
    expect(tester.takeException(), isNull);
  });

  group('ciclo de vida FCM silencioso (W13-7)', () {
    testWidgets(
      'sincroniza silenciosamente sin pedir permiso cuando notificationsEnabled es true',
      (tester) async {
        final push = _FakePushDeviceLifecycle();
        await _pumpShell(
          tester,
          connectivity: FakeConnectivityService(online: true),
          storage: storage,
          pushDeviceService: push,
          client: MockClient((request) async {
            if (request.url.path.endsWith('/users/me')) {
              return _profile(notificationsEnabled: true);
            }
            return _route(request);
          }),
        );
        await tester.pumpAndSettle();

        expect(find.text('Hola, Ana'), findsOneWidget);
        expect(push.syncCalls, hasLength(1));
        expect(push.syncCalls.single.notificationsEnabled, isTrue);
        expect(push.syncCalls.single.requestPermissionIfNeeded, isFalse);
      },
    );

    testWidgets(
      'respeta notificationsEnabled en false sin pedir permisos intrusivos',
      (tester) async {
        final push = _FakePushDeviceLifecycle();
        await _pumpShell(
          tester,
          connectivity: FakeConnectivityService(online: true),
          storage: storage,
          pushDeviceService: push,
          client: MockClient((request) async {
            if (request.url.path.endsWith('/users/me')) {
              return _profile(notificationsEnabled: false);
            }
            return _route(request);
          }),
        );
        await tester.pumpAndSettle();

        expect(find.text('Hola, Ana'), findsOneWidget);
        expect(push.syncCalls, hasLength(1));
        expect(push.syncCalls.single.notificationsEnabled, isFalse);
        expect(push.syncCalls.single.requestPermissionIfNeeded, isFalse);
      },
    );

    testWidgets('degrada en silencio si la sincronización FCM falla', (
      tester,
    ) async {
      final push = _FakePushDeviceLifecycle()
        ..syncError = Exception('sin Play Services');
      await _pumpShell(
        tester,
        connectivity: FakeConnectivityService(online: true),
        storage: storage,
        pushDeviceService: push,
        client: MockClient((request) async {
          if (request.url.path.endsWith('/users/me')) {
            return _profile(notificationsEnabled: true);
          }
          return _route(request);
        }),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hola, Ana'), findsOneWidget);
      expect(push.syncCalls, hasLength(1));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'AppShellPage con HomeShellPage y ProfilePage comparten el mismo PushDeviceScope al cerrar sesión',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 6000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final previousStorage = appSessionStorage;
        appSessionStorage = storage;
        addTearDown(() => appSessionStorage = previousStorage);

        final push = _FakePushDeviceLifecycle();
        final profileRepo = settings_fakes.FakeProfileRepository(
          profile: settings_fakes.sampleProfileWithNotifications(true),
        );
        final router = GoRouter(
          initialLocation: '/app',
          routes: [
            StatefulShellRoute.indexedStack(
              builder: (context, state, navigationShell) =>
                  AppShellPage(navigationShell: navigationShell),
              branches: [
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/app',
                      builder: (context, state) => HomeShellPage(
                        apiClient: ApiClient(
                          storage: storage,
                          httpClient: MockClient((request) async {
                            if (request.url.path.endsWith('/users/me')) {
                              return _profile(notificationsEnabled: true);
                            }
                            return _route(request);
                          }),
                        ),
                        sessionStorage: storage,
                        connectivityService: FakeConnectivityService(
                          online: true,
                        ),
                        stepsSensor: FakeStepsSensor(
                          snapshots: [StepsSnapshot.unavailableDevice],
                        ),
                      ),
                    ),
                  ],
                ),
                for (final path in const [
                  '/app/entrenamientos',
                  '/app/comidas',
                  '/app/ejercicios',
                  '/app/progreso',
                ])
                  StatefulShellBranch(
                    routes: [
                      GoRoute(
                        path: path,
                        builder: (context, state) => const SizedBox.shrink(),
                      ),
                    ],
                  ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/app/perfil',
                      builder: (context, state) => ProfilePage(
                        repository: profileRepo,
                        reminderService: settings_fakes.FakeReminderService(),
                        biometricService: settings_fakes.FakeBiometricService(),
                        exportSharer: settings_fakes.FakeExportSharer(),
                        connectivityService:
                            settings_fakes.FakeConnectivityService(
                              online: true,
                            ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            GoRoute(
              path: '/login',
              builder: (context, state) => const Text('Pantalla login'),
            ),
          ],
        );

        await tester.pumpWidget(
          PushDeviceScope(
            service: push,
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();

        expect(push.syncCalls, hasLength(1));

        await tester.tap(
          find.descendant(
            of: find.byType(GlassBottomNavBar),
            matching: find.text('Perfil'),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('profile-logout-button')));
        await tester.pumpAndSettle();
        // UX-07: cerrar sesión pide confirmación.
        await tester.tap(find.byKey(const Key('logout-confirm')));
        await tester.pumpAndSettle();

        expect(push.revokeCalls, 1);
        expect(storage.accessToken, isNull);
        expect(find.text('Pantalla login'), findsOneWidget);
        expect(push.disposeCalls, 0);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'AppShellPage, HomeShellPage y ProfilePage comparten el mismo PushDeviceScope y apagar P3 detiene onTokenRefresh',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 6000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final gateway = _FakeFcmGateway(token: 'tok-initial');
        final tokenApi = _FakeDeviceTokenClient();
        final sharedPush = PushDeviceLifecycleService(
          gateway: gateway,
          api: tokenApi,
          storage: storage,
        );
        addTearDown(() async {
          await sharedPush.dispose();
          await gateway.close();
        });

        final profileRepo = settings_fakes.FakeProfileRepository(
          profile: settings_fakes.sampleProfileWithNotifications(true),
        );
        final router = GoRouter(
          initialLocation: '/app',
          routes: [
            StatefulShellRoute.indexedStack(
              builder: (context, state, navigationShell) =>
                  AppShellPage(navigationShell: navigationShell),
              branches: [
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/app',
                      builder: (context, state) => HomeShellPage(
                        apiClient: ApiClient(
                          storage: storage,
                          httpClient: MockClient((request) async {
                            if (request.url.path.endsWith('/users/me')) {
                              return _profile(notificationsEnabled: true);
                            }
                            return _route(request);
                          }),
                        ),
                        sessionStorage: storage,
                        connectivityService: FakeConnectivityService(
                          online: true,
                        ),
                        stepsSensor: FakeStepsSensor(
                          snapshots: [StepsSnapshot.unavailableDevice],
                        ),
                      ),
                    ),
                  ],
                ),
                for (final path in const [
                  '/app/entrenamientos',
                  '/app/comidas',
                  '/app/ejercicios',
                  '/app/progreso',
                ])
                  StatefulShellBranch(
                    routes: [
                      GoRoute(
                        path: path,
                        builder: (context, state) => const SizedBox.shrink(),
                      ),
                    ],
                  ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/app/perfil',
                      builder: (context, state) => ProfilePage(
                        repository: profileRepo,
                        reminderService: settings_fakes.FakeReminderService(),
                        biometricService: settings_fakes.FakeBiometricService(),
                        exportSharer: settings_fakes.FakeExportSharer(),
                        connectivityService:
                            settings_fakes.FakeConnectivityService(
                              online: true,
                            ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            GoRoute(
              path: '/login',
              builder: (context, state) => const Text('Pantalla login'),
            ),
          ],
        );

        await tester.pumpWidget(
          PushDeviceScope(
            service: sharedPush,
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();

        expect(tokenApi.registered, [
          (token: 'tok-initial', platform: 'android'),
        ]);
        expect(gateway.hasRefreshListener, isTrue);

        // Una rotación de token mientras P3 está encendido se registra.
        gateway.emitRefresh('tok-rotated-1');
        await tester.pumpAndSettle();
        expect(tokenApi.registered.map((e) => e.token), [
          'tok-initial',
          'tok-rotated-1',
        ]);

        // Navega a Perfil por la barra y apaga el interruptor P3 usando el mismo servicio del scope.
        await tester.tap(
          find.descendant(
            of: find.byType(GlassBottomNavBar),
            matching: find.text('Perfil'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('reminder-switch')), findsOneWidget);

        expect(
          PushDeviceScope.maybeOf(tester.element(find.byType(ProfilePage))),
          same(sharedPush),
        );
        expect(gateway.hasRefreshListener, isTrue);

        await tester.tap(find.byKey(const Key('reminder-switch')));
        await tester.pumpAndSettle();
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pumpAndSettle();

        expect(profileRepo.profile!.preferences.notificationsEnabled, isFalse);
        expect(gateway.hasRefreshListener, isFalse);
        expect(tokenApi.revoked, ['tok-rotated-1']);

        // Vuelve a Inicio por la barra: un onTokenRefresh posterior no vuelve a registrar.
        await tester.tap(
          find.descendant(
            of: find.byType(GlassBottomNavBar),
            matching: find.text('Inicio'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Hola, Ana'), findsOneWidget);

        gateway.emitRefresh('tok-after-disable');
        await tester.pumpAndSettle();
        expect(tokenApi.registered.map((e) => e.token), [
          'tok-initial',
          'tok-rotated-1',
        ]);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'consume PushDeviceScope sin llamar dispose() al desmontar el shell ni sobre servicio inyectado',
      (tester) async {
        final scopedPush = _FakePushDeviceLifecycle();
        final router = GoRouter(
          initialLocation: '/app',
          routes: [
            GoRoute(
              path: '/app',
              builder: (context, state) => HomeShellPage(
                apiClient: ApiClient(
                  storage: storage,
                  httpClient: MockClient((request) async {
                    if (request.url.path.endsWith('/users/me')) {
                      return _profile(notificationsEnabled: true);
                    }
                    return _route(request);
                  }),
                ),
                sessionStorage: storage,
                connectivityService: FakeConnectivityService(online: true),
                stepsSensor: FakeStepsSensor(
                  snapshots: [StepsSnapshot.unavailableDevice],
                ),
              ),
            ),
            GoRoute(
              path: '/login',
              builder: (context, state) => const Text('Pantalla login'),
            ),
          ],
        );

        await tester.pumpWidget(
          PushDeviceScope(
            service: scopedPush,
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();
        expect(scopedPush.syncCalls, hasLength(1));

        // Desmonta HomeShellPage: el dueño del servicio es PushDeviceScope, no el shell.
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        expect(scopedPush.disposeCalls, 0);

        // Tampoco dispone un servicio inyectado por parámetro.
        final injectedPush = _FakePushDeviceLifecycle();
        await _pumpShell(
          tester,
          connectivity: FakeConnectivityService(online: true),
          storage: storage,
          pushDeviceService: injectedPush,
          client: MockClient((request) async {
            if (request.url.path.endsWith('/users/me')) {
              return _profile(notificationsEnabled: true);
            }
            return _route(request);
          }),
        );
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        expect(injectedPush.disposeCalls, 0);
      },
    );

    testWidgets(
      'montado de forma aislada sin PushDeviceScope crea y libera su propia instancia sin errores',
      (tester) async {
        await _pumpShell(
          tester,
          connectivity: FakeConnectivityService(online: true),
          storage: storage,
          client: MockClient((request) async {
            if (request.url.path.endsWith('/users/me')) {
              return _profile(notificationsEnabled: true);
            }
            return _route(request);
          }),
        );
        await tester.pumpAndSettle();

        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('P3 recordatorio dentro de la app (degradación)', () {
    Future<void> pumpWith(
      WidgetTester tester, {
      required settings_fakes.FakeReminderService reminders,
      required bool enabled,
      DateTime? now,
    }) async {
      await _pumpShell(
        tester,
        connectivity: FakeConnectivityService(online: true),
        storage: FakeSessionStorage(),
        pushDeviceService: _FakePushDeviceLifecycle(),
        reminderService: reminders,
        clock: () => now ?? DateTime(2026, 12, 3, 20, 30),
        client: MockClient((request) async {
          if (request.url.path.endsWith('/users/me')) {
            return _profile(notificationsEnabled: enabled);
          }
          return _route(request);
        }),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('sin permiso y después de las 20:00 muestra el aviso', (
      tester,
    ) async {
      final reminders = settings_fakes.FakeReminderService(
        status: ReminderPermission.permanentlyDenied,
      );
      await pumpWith(tester, reminders: reminders, enabled: true);

      expect(find.byKey(const Key('home-in-app-reminder')), findsOneWidget);
      expect(find.text('Recordatorio diario'), findsOneWidget);
      await tester.tap(find.text('Abrir ajustes'));
      await tester.pumpAndSettle();
      expect(reminders.settingsOpened, 1);

      await tester.tap(find.text('Entendido'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-in-app-reminder')), findsNothing);
      expect(reminders.scheduled, 0);
    });

    testWidgets('negado sin «para siempre»: aviso sin «Abrir ajustes»', (
      tester,
    ) async {
      await pumpWith(
        tester,
        reminders: settings_fakes.FakeReminderService(
          status: ReminderPermission.denied,
        ),
        enabled: true,
      );
      expect(find.byKey(const Key('home-in-app-reminder')), findsOneWidget);
      expect(find.text('Abrir ajustes'), findsNothing);
    });

    testWidgets('antes de la hora del recordatorio no avisa', (tester) async {
      await pumpWith(
        tester,
        reminders: settings_fakes.FakeReminderService(
          status: ReminderPermission.denied,
        ),
        enabled: true,
        now: DateTime(2026, 12, 3, 19, 59),
      );
      expect(find.byKey(const Key('home-in-app-reminder')), findsNothing);
    });

    testWidgets('con permiso no avisa y asegura el aviso programado', (
      tester,
    ) async {
      final reminders = settings_fakes.FakeReminderService();
      await pumpWith(tester, reminders: reminders, enabled: true);
      expect(find.byKey(const Key('home-in-app-reminder')), findsNothing);
      expect(reminders.scheduled, 1);
    });

    testWidgets('con el recordatorio apagado no consulta permisos', (
      tester,
    ) async {
      final reminders = settings_fakes.FakeReminderService(
        status: ReminderPermission.denied,
      );
      await pumpWith(tester, reminders: reminders, enabled: false);
      expect(find.byKey(const Key('home-in-app-reminder')), findsNothing);
      expect(reminders.checks, 0);
    });
  });
}

/// Cuenta las consultas del badge (QA-12, H-02).
class _CountingNotificationsRepository
    extends FakeRefreshNotificationsRepository {
  _CountingNotificationsRepository() : super(seed: refreshSeed());

  int unreadCountCalls = 0;

  @override
  Future<int> fetchUnreadCount() {
    unreadCountCalls++;
    return super.fetchUnreadCount();
  }
}
