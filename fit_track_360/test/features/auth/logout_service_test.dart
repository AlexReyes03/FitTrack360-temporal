import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:fit_track_360/core/network/api_client.dart';
import 'package:fit_track_360/core/notifications/fcm_messaging_gateway.dart';
import 'package:fit_track_360/core/session_storage.dart';
import 'package:fit_track_360/features/auth/data/firebase_auth_service.dart';
import 'package:fit_track_360/features/auth/data/google_auth_gateway.dart';
import 'package:fit_track_360/features/auth/data/logout_service.dart';
import 'package:fit_track_360/features/auth/data/pending_registration_store.dart';
import 'package:fit_track_360/features/notifications/data/device_token_api.dart';
import 'package:fit_track_360/features/notifications/data/push_device_lifecycle_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// AUD-09 (I-14): al cerrar sesión, el token FCM se da de baja con el Bearer
/// vigente antes de invalidar la sesión, y el cierre nunca se bloquea.

class _RecordingStorage implements SessionStorage {
  _RecordingStorage(this.events);

  final List<String> events;
  String? accessToken = 'access-ana';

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
  Future<void> clear() async {
    events.add('session-cleared');
    accessToken = null;
  }
}

class _Gateway implements FcmMessagingGateway {
  @override
  bool get isSupported => true;

  @override
  String? get platformName => 'ios';

  @override
  Future<FcmAuthorizationStatus> requestPermission() async =>
      FcmAuthorizationStatus.authorized;

  @override
  Future<FcmAuthorizationStatus> getNotificationSettings() async =>
      FcmAuthorizationStatus.authorized;

  @override
  Future<String?> getToken() async => 'fcm-shared-phone';

  @override
  Stream<String> get onTokenRefresh => const Stream.empty();

  @override
  Future<void> deleteToken() async {}
}

/// Push cuya baja nunca responde (red colgada).
class _HangingPush implements PushDeviceLifecycle {
  int revokeCalls = 0;

  @override
  Future<void> deactivateAndRevoke() {
    revokeCalls++;
    return Completer<void>().future;
  }

  @override
  Future<void> syncForActiveSession({
    required bool notificationsEnabled,
    bool requestPermissionIfNeeded = false,
  }) async {}

  @override
  Future<void> dispose() async {}
}

class _NoFirebase extends Fake implements FirebaseAuth {}

class _NoGoogle extends Fake implements GoogleAuthGateway {}

/// Sesión de Firebase que registra cuándo se cierra.
class _RecordingFirebaseAuth extends FirebaseAuthService {
  _RecordingFirebaseAuth(this.events)
    : super(
        auth: _NoFirebase(),
        googleAuth: _NoGoogle(),
        pendingRegistrations: InMemoryPendingRegistrationStore(),
      );

  final List<String> events;

  @override
  Future<void> logout() async => events.add('firebase-signed-out');
}

void main() {
  late List<String> events;
  late _RecordingStorage storage;
  late List<http.Request> requests;

  PushDeviceLifecycleService realPush(MockClient httpClient) =>
      PushDeviceLifecycleService(
        gateway: _Gateway(),
        api: DeviceTokenApi(
          ApiClient(storage: storage, httpClient: httpClient),
        ),
        storage: storage,
      );

  setUp(() {
    events = [];
    storage = _RecordingStorage(events);
    requests = [];
  });

  test(
    'da de baja el token con el Bearer vigente antes de limpiar la sesión',
    () async {
      final client = MockClient((request) async {
        requests.add(request);
        events.add('revoke:${request.url.path}');
        return http.Response('', 204);
      });

      await LogoutService(
        storage: storage,
        revoke: ({required idToken}) async => events.add('session-revoked'),
        pushDeviceService: realPush(client),
      ).logout();

      expect(events, [
        'revoke:/api/v1/notifications/devices/revoke',
        'session-revoked',
        'session-cleared',
      ]);
      final revoke = requests.single;
      expect(revoke.method, 'POST');
      expect(revoke.headers['Authorization'], 'Bearer access-ana');
      expect(jsonDecode(revoke.body), {'token': 'fcm-shared-phone'});
      expect(revoke.url.toString(), isNot(contains('fcm-shared-phone')));
      expect(storage.accessToken, isNull);
    },
  );

  test(
    'con FirebaseAuthService da de baja el token antes del signOut',
    () async {
      final client = MockClient((request) async {
        events.add('revoke:${request.url.path}');
        return http.Response('', 204);
      });

      await LogoutService(
        storage: storage,
        firebaseAuth: _RecordingFirebaseAuth(events),
        pushDeviceService: realPush(client),
      ).logout();

      expect(events, [
        'revoke:/api/v1/notifications/devices/revoke',
        'firebase-signed-out',
      ]);
    },
  );

  test('sin red el cierre de sesión continúa y limpia la sesión', () async {
    final client = MockClient((_) async => throw http.ClientException('red'));

    await LogoutService(
      storage: storage,
      revoke: ({required idToken}) async => events.add('session-revoked'),
      pushDeviceService: realPush(client),
    ).logout();

    expect(events, ['session-revoked', 'session-cleared']);
    expect(storage.accessToken, isNull);
  });

  test('si la baja falla con 500 el cierre de sesión continúa', () async {
    final client = MockClient((_) async => http.Response('{}', 500));

    await LogoutService(
      storage: storage,
      revoke: ({required idToken}) async {},
      pushDeviceService: realPush(client),
    ).logout();

    expect(events, ['session-cleared']);
  });

  testWidgets(
    'si la baja no responde, el timeout corto libera el cierre de sesión',
    (tester) async {
      final push = _HangingPush();
      var done = false;

      unawaited(
        LogoutService(
          storage: storage,
          revoke: ({required idToken}) async {},
          pushDeviceService: push,
        ).logout().then((_) => done = true),
      );

      await tester.pump(const Duration(seconds: 3));
      expect(done, isFalse);
      expect(storage.accessToken, 'access-ana');

      await tester.pump(const Duration(seconds: 2));
      expect(push.revokeCalls, 1);
      expect(done, isTrue);
      expect(storage.accessToken, isNull);
    },
  );

  test('tras eliminar la cuenta no intenta dar de baja el token', () async {
    final push = _HangingPush();

    await LogoutService(
      storage: storage,
      revoke: ({required idToken}) async {},
      pushDeviceService: push,
    ).logout(revokeRemote: false);

    expect(push.revokeCalls, 0);
    expect(storage.accessToken, isNull);
  });
}
