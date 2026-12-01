import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:fit_track_360/core/network/api_client.dart';
import 'package:fit_track_360/core/session_storage.dart';
import 'package:fit_track_360/features/auth/data/auth_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../features/exercises/support/exercise_test_support.dart';

class _RefreshStorage implements SessionStorage {
  String? access = 'access';

  @override
  Future<String?> readAccessToken({bool forceRefresh = false}) async {
    if (forceRefresh) {
      access = access == null ? null : 'renewed';
    }
    return access;
  }

  @override
  Future<String?> readRefreshToken() async => 'refresh';

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {}

  @override
  Future<void> clear() async {
    access = null;
  }
}

/// Sesión que ya no puede renovarse: `forceRefresh` devuelve null.
class _ExpiredStorage implements SessionStorage {
  @override
  Future<String?> readAccessToken({bool forceRefresh = false}) async =>
      forceRefresh ? null : 'caducado';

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

/// ID token con forma de JWT cuyo payload lleva el uid de Firebase.
String _jwt(String uid) {
  String part(Map<String, Object> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  return '${part({'alg': 'none'})}.${part({'user_id': uid, 'sub': uid})}.firma';
}

/// Sesión con renovación programable: cuenta los refresh forzados y las
/// limpiezas, y expone el uid del usuario actual.
class _ScriptedStorage implements SessionStorage, SessionUidProvider {
  _ScriptedStorage({
    required this.token,
    required this.onRefresh,
    this.currentUid,
  });

  String? token;
  Future<String?> Function() onRefresh;
  @override
  String? currentUid;

  int forcedRefreshes = 0;
  int clears = 0;

  @override
  Future<String?> readAccessToken({bool forceRefresh = false}) async {
    if (!forceRefresh) return token;
    forcedRefreshes++;
    final renewed = await onRefresh();
    token = renewed;
    return renewed;
  }

  @override
  Future<String?> readRefreshToken() async => null;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {}

  @override
  Future<void> clear() async {
    clears++;
    token = null;
    currentUid = null;
  }
}

/// Cuenta las invalidaciones de sesión emitidas durante la prueba.
int Function() _countInvalidations() {
  var invalidations = 0;
  void listener() => invalidations++;
  appSessionInvalidations.addListener(listener);
  addTearDown(() => appSessionInvalidations.removeListener(listener));
  return () => invalidations;
}

Future<File> _tempImage() async {
  final dir = await Directory.systemTemp.createTemp('ft360-refresh-');
  addTearDown(() => dir.delete(recursive: true));
  final file = File('${dir.path}/foto.jpg');
  await file.writeAsBytes(const [0xFF, 0xD8, 0xFF, 0xE0]);
  return file;
}

/// Responde 401 al token [rejected] y 200 a cualquier otro.
MockClient _rejecting(String rejected, {List<String?>? seen}) =>
    MockClient((request) async {
      final auth = request.headers['Authorization'];
      seen?.add(auth);
      if (auth == 'Bearer $rejected') return http.Response('', 401);
      return http.Response('{}', 200);
    });

void main() {
  group('renovación del token tras 401 (AUD-04)', () {
    final tokenA = _jwt('uid-a');

    group('error de red o temporal: conserva la sesión', () {
      final networkErrors = <String, Object Function()>{
        'FirebaseAuthException network-request-failed': () =>
            FirebaseAuthException(code: 'network-request-failed'),
        'FirebaseAuthException too-many-requests': () =>
            FirebaseAuthException(code: 'too-many-requests'),
        'SocketException': () => const SocketException('sin red'),
        'TimeoutException': () => TimeoutException('lento'),
        'http.ClientException': () => http.ClientException('sin red'),
      };

      for (final entry in networkErrors.entries) {
        test(
          '${entry.key}: GET falla con error de red y no cierra sesión',
          () async {
            final storage = _ScriptedStorage(
              token: tokenA,
              currentUid: 'uid-a',
              onRefresh: () async => throw entry.value(),
            );
            final invalidations = _countInvalidations();
            final client = ApiClient(
              storage: storage,
              httpClient: _rejecting(tokenA),
            );
            addTearDown(client.dispose);

            await expectLater(
              client.get('/api/v1/users/me'),
              throwsA(
                isA<TokenRefreshNetworkException>().having(
                  (e) => e,
                  'es el error de red que maneja la UI',
                  isA<http.ClientException>(),
                ),
              ),
            );

            expect(storage.clears, 0);
            expect(storage.token, tokenA);
            expect(invalidations(), 0);
          },
        );
      }

      test('uploadFile también conserva la sesión ante error de red', () async {
        final storage = _ScriptedStorage(
          token: tokenA,
          currentUid: 'uid-a',
          onRefresh: () async =>
              throw FirebaseAuthException(code: 'network-request-failed'),
        );
        final invalidations = _countInvalidations();
        final client = ApiClient(
          storage: storage,
          httpClient: _rejecting(tokenA),
        );
        addTearDown(client.dispose);

        await expectLater(
          client.uploadFile('/api/v1/progress/photos', await _tempImage()),
          throwsA(isA<TokenRefreshNetworkException>()),
        );
        expect(storage.clears, 0);
        expect(invalidations(), 0);
      });
    });

    group('sesión inválida: limpia la sesión como hoy', () {
      for (final code in const [
        'user-not-found',
        'user-disabled',
        'user-token-expired',
        'invalid-user-token',
      ]) {
        test('FirebaseAuthException $code cierra sesión', () async {
          final storage = _ScriptedStorage(
            token: tokenA,
            currentUid: 'uid-a',
            onRefresh: () async => throw FirebaseAuthException(code: code),
          );
          final invalidations = _countInvalidations();
          final client = ApiClient(
            storage: storage,
            httpClient: _rejecting(tokenA),
          );
          addTearDown(client.dispose);

          await expectLater(
            client.get('/api/v1/users/me'),
            throwsA(isA<SessionExpiredException>()),
          );
          expect(storage.clears, 1);
          expect(invalidations(), 1);
        });
      }

      test('sin usuario (refresh devuelve null) cierra sesión', () async {
        final storage = _ScriptedStorage(
          token: tokenA,
          currentUid: 'uid-a',
          onRefresh: () async => null,
        );
        final client = ApiClient(
          storage: storage,
          httpClient: _rejecting(tokenA),
        );
        addTearDown(client.dispose);

        await expectLater(
          client.get('/api/v1/users/me'),
          throwsA(isA<SessionExpiredException>()),
        );
        expect(storage.clears, 1);
      });

      test(
        'uploadFile cierra sesión si la cuenta está deshabilitada',
        () async {
          final storage = _ScriptedStorage(
            token: tokenA,
            currentUid: 'uid-a',
            onRefresh: () async =>
                throw FirebaseAuthException(code: 'user-disabled'),
          );
          final client = ApiClient(
            storage: storage,
            httpClient: _rejecting(tokenA),
          );
          addTearDown(client.dispose);

          await expectLater(
            client.uploadFile('/api/v1/progress/photos', await _tempImage()),
            throwsA(isA<SessionExpiredException>()),
          );
          expect(storage.clears, 1);
        },
      );
    });

    group('renovación compartida entre peticiones concurrentes', () {
      test('tres 401 simultáneos provocan una sola renovación', () async {
        final gate = Completer<String?>();
        final renewed = _jwt('uid-a');
        final storage = _ScriptedStorage(
          token: tokenA,
          currentUid: 'uid-a',
          onRefresh: () => gate.future,
        );
        final client = ApiClient(
          storage: storage,
          httpClient: _rejecting(tokenA),
        );
        addTearDown(client.dispose);

        final responses = Future.wait([
          client.get('/api/v1/a'),
          client.post('/api/v1/b', body: {'x': 1}),
          client.delete('/api/v1/c'),
        ]);
        await pumpEventQueue();
        gate.complete('$renewed.v2');

        final results = await responses;
        expect(results.map((r) => r.statusCode), [200, 200, 200]);
        expect(storage.forcedRefreshes, 1);
      });

      test(
        'la renovación es compartida entre instancias de ApiClient',
        () async {
          final gate = Completer<String?>();
          final storage = _ScriptedStorage(
            token: tokenA,
            currentUid: 'uid-a',
            onRefresh: () => gate.future,
          );
          final first = ApiClient(
            storage: storage,
            httpClient: _rejecting(tokenA),
          );
          final second = ApiClient(
            storage: storage,
            httpClient: _rejecting(tokenA),
          );
          addTearDown(first.dispose);
          addTearDown(second.dispose);

          final responses = Future.wait([
            first.get('/api/v1/a'),
            second.get('/api/v1/b'),
          ]);
          await pumpEventQueue();
          gate.complete('renovado');

          await responses;
          expect(storage.forcedRefreshes, 1);
        },
      );

      test(
        'tres 401 con sesión inválida limpian la sesión una sola vez',
        () async {
          final gate = Completer<String?>();
          final storage = _ScriptedStorage(
            token: tokenA,
            currentUid: 'uid-a',
            onRefresh: () => gate.future,
          );
          final invalidations = _countInvalidations();
          final client = ApiClient(
            storage: storage,
            httpClient: _rejecting(tokenA),
          );
          addTearDown(client.dispose);

          final calls = [
            client.get('/api/v1/a'),
            client.get('/api/v1/b'),
            client.get('/api/v1/c'),
          ].map((f) => f.then<Object?>((_) => null, onError: (Object e) => e));
          final errors = Future.wait(calls);
          await pumpEventQueue();
          gate.completeError(FirebaseAuthException(code: 'user-disabled'));

          expect(await errors, everyElement(isA<SessionExpiredException>()));
          expect(storage.forcedRefreshes, 1);
          expect(storage.clears, 1);
          expect(invalidations(), 1);
        },
      );

      test('tras terminar, un 401 posterior vuelve a renovar', () async {
        final storage = _ScriptedStorage(
          token: tokenA,
          currentUid: 'uid-a',
          onRefresh: () async => 'renovado',
        );
        final client = ApiClient(
          storage: storage,
          httpClient: _rejecting(tokenA),
        );
        addTearDown(client.dispose);

        await client.get('/api/v1/a');
        storage.token = tokenA;
        await client.get('/api/v1/b');

        expect(storage.forcedRefreshes, 2);
      });
    });

    group('uid del token rechazado', () {
      test('un 401 tardío de la cuenta A no cierra la sesión de B', () async {
        final tokenB = _jwt('uid-b');
        final gate = Completer<String?>();
        final storage = _ScriptedStorage(
          token: tokenA,
          currentUid: 'uid-a',
          onRefresh: () => gate.future,
        );
        final invalidations = _countInvalidations();
        final client = ApiClient(
          storage: storage,
          httpClient: _rejecting(tokenA),
        );
        addTearDown(client.dispose);

        final pending = client
            .get('/api/v1/users/me')
            .then<Object?>((_) => null, onError: (Object e) => e);
        await pumpEventQueue();
        // A cerró sesión y B inició mientras la petición de A seguía en vuelo.
        storage
          ..token = tokenB
          ..currentUid = 'uid-b';
        gate.completeError(FirebaseAuthException(code: 'user-token-expired'));

        expect(await pending, isA<StaleSessionResponseException>());
        expect(storage.clears, 0);
        expect(storage.token, tokenB);
        expect(invalidations(), 0);
      });

      test(
        'si B ya está activa al llegar el 401 de A ni siquiera renueva',
        () async {
          final storage = _ScriptedStorage(
            token: tokenA,
            currentUid: 'uid-b',
            onRefresh: () async => _jwt('uid-b'),
          );
          final seen = <String?>[];
          final client = ApiClient(
            storage: storage,
            httpClient: _rejecting(tokenA, seen: seen),
          );
          addTearDown(client.dispose);

          await expectLater(
            client.get('/api/v1/users/me'),
            throwsA(isA<StaleSessionResponseException>()),
          );
          // No se reintenta la petición de A con el token de B.
          expect(storage.forcedRefreshes, 0);
          expect(seen, hasLength(1));
          expect(storage.clears, 0);
        },
      );

      test('si el reintento da 401 con otra cuenta activa no limpia', () async {
        late final _ScriptedStorage storage;
        storage = _ScriptedStorage(
          token: tokenA,
          currentUid: 'uid-a',
          onRefresh: () async {
            // B inicia sesión mientras se renovaba el token de A.
            storage.currentUid = 'uid-b';
            return tokenA;
          },
        );
        final client = ApiClient(
          storage: storage,
          httpClient: MockClient((_) async => http.Response('', 401)),
        );
        addTearDown(client.dispose);

        await expectLater(
          client.get('/api/v1/users/me'),
          throwsA(isA<StaleSessionResponseException>()),
        );
        expect(storage.clears, 0);
      });

      test('mismo uid: el 401 sí limpia la sesión', () async {
        final storage = _ScriptedStorage(
          token: tokenA,
          currentUid: 'uid-a',
          onRefresh: () async =>
              throw FirebaseAuthException(code: 'user-token-expired'),
        );
        final client = ApiClient(
          storage: storage,
          httpClient: _rejecting(tokenA),
        );
        addTearDown(client.dispose);

        await expectLater(
          client.get('/api/v1/users/me'),
          throwsA(isA<SessionExpiredException>()),
        );
        expect(storage.clears, 1);
      });
    });
  });

  test('GET, POST, PATCH y DELETE usan el metodo HTTP correcto', () async {
    final methods = <String>[];
    final client = ApiClient(
      storage: _RefreshStorage(),
      httpClient: MockClient((request) async {
        methods.add(request.method);
        expect(request.headers['Authorization'], 'Bearer access');
        return http.Response('{}', 200);
      }),
    );
    addTearDown(client.dispose);

    await client.get('/api/v1/ping');
    await client.post('/api/v1/ping', body: {'ok': true});
    await client.patch('/api/v1/ping', body: {'ok': true});
    await client.delete('/api/v1/ping');

    expect(methods, ['GET', 'POST', 'PATCH', 'DELETE']);
  });

  test('renueva el token y reintenta GET/POST/PATCH/DELETE tras 401', () async {
    final authorizations = <String?>[];
    final methods = <String>[];
    var calls = 0;
    final storage = _RefreshStorage();
    final client = ApiClient(
      storage: storage,
      httpClient: MockClient((request) async {
        calls++;
        methods.add(request.method);
        authorizations.add(request.headers['Authorization']);
        if (calls.isOdd) return http.Response('', 401);
        return http.Response('{}', 200);
      }),
    );
    addTearDown(client.dispose);

    await client.get('/api/v1/a');
    storage.access = 'access';
    await client.post('/api/v1/b', body: {'x': 1});
    storage.access = 'access';
    await client.patch('/api/v1/c', body: {'x': 1});
    storage.access = 'access';
    await client.delete('/api/v1/d');

    expect(methods, [
      'GET',
      'GET',
      'POST',
      'POST',
      'PATCH',
      'PATCH',
      'DELETE',
      'DELETE',
    ]);
    expect(authorizations, [
      'Bearer access',
      'Bearer renewed',
      'Bearer access',
      'Bearer renewed',
      'Bearer access',
      'Bearer renewed',
      'Bearer access',
      'Bearer renewed',
    ]);
  });

  group('ApiClient.delete', () {
    test('envia DELETE con Bearer y sin cuerpo a la ruta indicada', () async {
      late http.Request captured;
      final client = ApiClient(
        storage: FakeSessionStorage(accessToken: 'token-1'),
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response('', 204);
        }),
      );
      addTearDown(client.dispose);

      final response = await client.delete('/api/v1/progress/photos/p1');

      expect(response.statusCode, 204);
      expect(captured.method, 'DELETE');
      expect(captured.url.toString(), '$apiBaseUrl/api/v1/progress/photos/p1');
      expect(captured.headers['Authorization'], 'Bearer token-1');
      expect(captured.body, isEmpty);
    });

    test('ante 401 renueva el token y reintenta el DELETE una vez', () async {
      final tokens = <String?>[];
      final client = ApiClient(
        storage: FakeSessionStorage(accessToken: 'renovado'),
        httpClient: MockClient((request) async {
          tokens.add(request.headers['Authorization']);
          return tokens.length == 1
              ? http.Response('', 401)
              : http.Response('', 204);
        }),
      );
      addTearDown(client.dispose);

      final response = await client.delete('/api/v1/users/me');

      expect(response.statusCode, 204);
      expect(tokens, hasLength(2));
    });

    test('si el reintento vuelve a dar 401 limpia la sesion', () async {
      final storage = FakeSessionStorage(accessToken: 'caducado');
      final client = ApiClient(
        storage: storage,
        httpClient: MockClient((_) async => http.Response('', 401)),
      );
      addTearDown(client.dispose);
      var invalidations = 0;
      void listener() => invalidations++;
      appSessionInvalidations.addListener(listener);
      addTearDown(() => appSessionInvalidations.removeListener(listener));

      await expectLater(
        client.delete('/api/v1/users/me'),
        throwsA(isA<SessionExpiredException>()),
      );
      expect(storage.accessToken, isNull);
      expect(invalidations, 1);
    });

    test('si el refresh falla notifica la invalidacion de sesion', () async {
      final client = ApiClient(
        storage: _ExpiredStorage(),
        httpClient: MockClient((_) async => http.Response('', 401)),
      );
      addTearDown(client.dispose);
      var invalidations = 0;
      void listener() => invalidations++;
      appSessionInvalidations.addListener(listener);
      addTearDown(() => appSessionInvalidations.removeListener(listener));

      await expectLater(
        client.get('/api/v1/users/me'),
        throwsA(isA<SessionExpiredException>()),
      );

      expect(invalidations, 1);
    });
  });
}
