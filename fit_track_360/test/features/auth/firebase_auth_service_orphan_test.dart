import 'package:firebase_auth/firebase_auth.dart';
import 'package:fit_track_360/features/auth/data/auth_api.dart';
import 'package:fit_track_360/features/auth/data/firebase_auth_service.dart';
import 'package:fit_track_360/features/auth/data/google_auth_gateway.dart';
import 'package:fit_track_360/features/auth/domain/auth_messages.dart';
import 'package:fit_track_360/features/auth/presentation/auth_error_messages.dart';
import 'package:flutter_test/flutter_test.dart';

/// QA-06: identidad de Firebase sin perfil en Nest tras eliminar la cuenta.

class _FakeUser extends Fake implements User {
  int deleteCalls = 0;

  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async => 'id-token';

  @override
  Future<void> updateDisplayName(String? displayName) async {}

  @override
  Future<void> delete() async => deleteCalls++;
}

class _FakeCredential extends Fake implements UserCredential {
  _FakeCredential(this.user);

  @override
  final User user;
}

class _FakeFirebaseAuth extends Fake implements FirebaseAuth {
  /// La identidad sigue viva en Firebase (el borrado quedó pendiente).
  bool identityExists = true;
  final String password = 'secreta123';
  final user = _FakeUser();
  bool signedIn = false;
  int createCalls = 0;
  int signOutCalls = 0;

  @override
  User? get currentUser => signedIn ? user : null;

  @override
  Future<UserCredential> createUserWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    createCalls++;
    if (identityExists) {
      throw FirebaseAuthException(code: 'email-already-in-use');
    }
    identityExists = true;
    signedIn = true;
    return _FakeCredential(user);
  }

  @override
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    if (!identityExists || password != this.password) {
      throw FirebaseAuthException(code: 'invalid-credential');
    }
    signedIn = true;
    return _FakeCredential(user);
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    signedIn = false;
  }
}

class _NoGoogle implements GoogleAuthGateway {
  @override
  Future<GoogleAuthTokens> signIn() => throw UnimplementedError();

  @override
  Future<void> signOut() async {}
}

const _profile = AuthUser(
  id: 'user-2',
  email: 'ana@test.com',
  username: 'ana',
  displayName: 'Ana',
  firebaseUid: 'uid-ana',
);

const _notSynced = AuthApiException(
  'Usuario no sincronizado',
  statusCode: 401,
  serverMessage: 'Usuario no sincronizado',
);

const _accountDeleted = AuthApiException(
  'Cuenta eliminada',
  statusCode: 401,
  serverMessage: 'Cuenta eliminada',
);

void main() {
  late _FakeFirebaseAuth auth;
  late List<String> registered;
  late Object? sessionError;
  late Object? registerError;

  FirebaseAuthService service() => FirebaseAuthService(
    auth: auth,
    googleAuth: _NoGoogle(),
    syncSessionFn: ({required idToken}) async {
      final error = sessionError;
      if (error != null) throw error;
      return _profile;
    },
    syncRegisterFn:
        ({
          required idToken,
          required username,
          required displayName,
          required privacyConsent,
          required privacyNoticeVersion,
        }) async {
          final error = registerError;
          if (error != null) throw error;
          registered.add(username);
          return _profile;
        },
  );

  Future<AuthUser> register({String password = 'secreta123'}) =>
      service().register(
        email: 'ana@test.com',
        password: password,
        username: 'ana',
        displayName: 'Ana',
        privacyConsent: true,
        privacyNoticeVersion: '2',
      );

  setUp(() {
    auth = _FakeFirebaseAuth();
    registered = [];
    sessionError = _notSynced;
    registerError = null;
  });

  group('login de una identidad huérfana', () {
    test(
      'cierra la sesión de Firebase y explica cómo recrear el perfil',
      () async {
        final error = await service()
            .login(email: 'ana@test.com', password: 'secreta123')
            .then<Object?>((_) => null, onError: (Object e) => e);

        expect(error, isA<AuthApiException>());
        expect(auth.signedIn, isFalse, reason: 'sin sesión a medias');
        expect(
          describeAuthError(error!, AuthFlow.login),
          AuthMessages.accountNotSynced,
        );
        expect(AuthMessages.accountNotSynced, contains('Crear perfil'));
      },
    );

    test('si el servidor terminó de borrar la identidad lo informa', () async {
      sessionError = _accountDeleted;
      final error = await service()
          .login(email: 'ana@test.com', password: 'secreta123')
          .then<Object?>((_) => null, onError: (Object e) => e);

      expect(auth.signedIn, isFalse);
      expect(
        describeAuthError(error!, AuthFlow.login),
        AuthMessages.accountDeleted,
      );
    });
  });

  group('registro con el correo de una identidad huérfana', () {
    test(
      'recrea el perfil con la misma identidad y su consentimiento',
      () async {
        final user = await register();

        expect(user, _profile);
        expect(registered, ['ana']);
        expect(auth.signedIn, isTrue);
        expect(auth.user.deleteCalls, 0, reason: 'no borra la identidad');
      },
    );

    test('con otra contraseña conserva «Ya existe una cuenta»', () async {
      await expectLater(
        register(password: 'otra-clave'),
        throwsA(
          isA<AuthApiException>().having(
            (e) => e.message,
            'message',
            AuthMessages.emailAlreadyRegistered,
          ),
        ),
      );
      expect(registered, isEmpty);
      expect(auth.signedIn, isFalse);
    });

    test('si el perfil existe pide iniciar sesión sin duplicarlo', () async {
      sessionError = null;
      await expectLater(
        register(),
        throwsA(
          isA<AuthApiException>().having(
            (e) => e.message,
            'message',
            AuthMessages.accountAlreadyRegistered,
          ),
        ),
      );
      expect(registered, isEmpty);
      expect(auth.signedIn, isFalse);
    });

    test(
      'si el servidor acaba de borrar la identidad crea una nueva',
      () async {
        // El backend borra la identidad al reintentar en /auth/session.
        final user =
            await FirebaseAuthService(
              auth: auth,
              googleAuth: _NoGoogle(),
              syncSessionFn: ({required idToken}) async {
                auth.identityExists = false;
                throw _accountDeleted;
              },
              syncRegisterFn:
                  ({
                    required idToken,
                    required username,
                    required displayName,
                    required privacyConsent,
                    required privacyNoticeVersion,
                  }) async {
                    registered.add(username);
                    return _profile;
                  },
            ).register(
              email: 'ana@test.com',
              password: 'secreta123',
              username: 'ana',
              displayName: 'Ana',
              privacyConsent: true,
              privacyNoticeVersion: '2',
            );

        expect(user, _profile);
        expect(registered, ['ana']);
        expect(auth.createCalls, 2);
      },
    );

    test('si falla el alta cierra sesión sin borrar la identidad', () async {
      registerError = const AuthApiException(
        'El usuario ya esta registrado',
        statusCode: 409,
        serverMessage: 'El usuario ya esta registrado',
      );
      await expectLater(register(), throwsA(isA<AuthApiException>()));
      expect(auth.signedIn, isFalse);
      expect(auth.user.deleteCalls, 0);
    });
  });
}
