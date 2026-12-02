import 'package:firebase_auth/firebase_auth.dart';
import 'package:fit_track_360/features/auth/data/auth_api.dart';
import 'package:fit_track_360/features/auth/data/firebase_auth_service.dart';
import 'package:fit_track_360/features/auth/data/google_auth_gateway.dart';
import 'package:fit_track_360/features/auth/data/pending_registration_store.dart';
import 'package:fit_track_360/features/auth/domain/auth_messages.dart';
import 'package:fit_track_360/features/auth/domain/email_verification.dart';
import 'package:fit_track_360/features/auth/presentation/auth_error_messages.dart';
import 'package:flutter_test/flutter_test.dart';

/// QA-06: identidad de Firebase sin perfil en Nest tras eliminar la cuenta.
///
/// B1: en casos QA-06 (no de verificación) el huérfano previo se stubbea con
/// [emailVerified] = true. A1: tras `accountDeleted` el alta nueva sigue
/// AUD-02 (correo de verificación, sin AuthUser inmediato).

class _FakeUser extends Fake implements User {
  int deleteCalls = 0;
  int sendCalls = 0;
  Object? sendError;

  /// Por defecto true: tests QA-06 sobre huérfanos previos (B1).
  @override
  bool emailVerified = true;

  @override
  final String uid = 'uid-ana';

  @override
  final String email = 'ana@test.com';

  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async => 'id-token';

  @override
  Future<void> updateDisplayName(String? displayName) async {}

  @override
  Future<void> sendEmailVerification([ActionCodeSettings? settings]) async {
    sendCalls++;
    final error = sendError;
    if (error != null) throw error;
  }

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
    // Alta nueva (A1): el correo aún no está verificado.
    user.emailVerified = false;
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
  late InMemoryPendingRegistrationStore pending;
  late List<String> registered;
  late Object? sessionError;
  late Object? registerError;

  FirebaseAuthService service() => FirebaseAuthService(
    auth: auth,
    googleAuth: _NoGoogle(),
    pendingRegistrations: pending,
    revokeSessionFn: ({required idToken}) async {},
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
    pending = InMemoryPendingRegistrationStore();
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

    test(
      'B1: correo sin verificar lleva a verificación con la sesión viva',
      () async {
        auth.user.emailVerified = false;
        final error = await service()
            .login(email: 'ana@test.com', password: 'secreta123')
            .then<Object?>((_) => null, onError: (Object e) => e);

        expect(error, isA<EmailVerificationRequiredException>());
        expect(
          (error! as EmailVerificationRequiredException).email,
          'ana@test.com',
        );
        expect(auth.signedIn, isTrue, reason: 'sesión viva para verificar');
      },
    );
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

    test('con otra contraseña dice que ya existe y cómo entrar', () async {
      await expectLater(
        register(password: 'otra-clave'),
        throwsA(
          isA<AuthApiException>().having(
            (e) => e.message,
            'message',
            AuthMessages.emailRegisteredSignIn,
          ),
        ),
      );
      expect(AuthMessages.emailRegisteredSignIn, contains('Ya existe'));
      expect(AuthMessages.emailRegisteredSignIn, contains('Inicia sesión'));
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
      'A1: si el servidor acaba de borrar la identidad, alta con verificación',
      () async {
        // El backend borra la identidad al reintentar en /auth/session.
        final error =
            await FirebaseAuthService(
                  auth: auth,
                  googleAuth: _NoGoogle(),
                  pendingRegistrations: pending,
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
                )
                .register(
                  email: 'ana@test.com',
                  password: 'secreta123',
                  username: 'ana',
                  displayName: 'Ana',
                  privacyConsent: true,
                  privacyNoticeVersion: '2',
                )
                .then<Object?>((_) => null, onError: (Object e) => e);

        expect(error, isA<EmailVerificationRequiredException>());
        expect(
          (error! as EmailVerificationRequiredException).email,
          'ana@test.com',
        );
        expect(registered, isEmpty, reason: 'Nest espera la verificación');
        expect(auth.createCalls, 2);
        expect(auth.user.sendCalls, 1);
        expect(auth.signedIn, isTrue, reason: 'sesión viva para verificar');
        expect(await pending.read('uid-ana'), isNotNull);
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

  group('QA-11: registro con un correo que existe sin verificar', () {
    setUp(() => auth.user.emailVerified = false);

    test('lleva a «Verifica tu correo» con la sesión viva y reenvía', () async {
      final error = await register().then<Object?>(
        (_) => null,
        onError: (Object e) => e,
      );

      expect(error, isA<EmailVerificationRequiredException>());
      expect(
        (error! as EmailVerificationRequiredException).email,
        'ana@test.com',
      );
      expect(auth.signedIn, isTrue, reason: 'sesión viva para verificar');
      expect(auth.user.sendCalls, 1);
      expect(registered, isEmpty, reason: 'Nest espera la verificación');
      expect(auth.user.deleteCalls, 0);
      final saved = await pending.read('uid-ana');
      expect(saved?.username, 'ana');
      expect(saved?.displayName, 'Ana');
      expect(saved?.createdByRegistration, isFalse);
    });

    test('si Firebase limita el reenvío igual lleva a verificar', () async {
      auth.user.sendError = FirebaseAuthException(code: 'too-many-requests');

      await expectLater(
        register(),
        throwsA(isA<EmailVerificationRequiredException>()),
      );
      expect(auth.signedIn, isTrue);
    });

    test(
      'al verificar crea el perfil con los datos de este registro',
      () async {
        await register().then<Object?>((_) => null, onError: (Object e) => e);
        auth.user.emailVerified = true;

        expect(await service().completeSignIn(), _profile);
        expect(registered, ['ana']);
        expect(await pending.read('uid-ana'), isNull);
      },
    );

    test('«Usar otra cuenta» no borra la identidad que ya existía', () async {
      await register().then<Object?>((_) => null, onError: (Object e) => e);

      await service().useAnotherAccount();
      expect(auth.user.deleteCalls, 0);
      expect(auth.signedIn, isFalse);
      expect(await pending.read('uid-ana'), isNull);
    });
  });
}
