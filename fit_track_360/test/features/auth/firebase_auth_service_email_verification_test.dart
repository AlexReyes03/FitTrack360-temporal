import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:fit_track_360/features/auth/data/auth_api.dart';
import 'package:fit_track_360/features/auth/data/firebase_auth_service.dart';
import 'package:fit_track_360/features/auth/data/google_auth_gateway.dart';
import 'package:fit_track_360/features/auth/data/pending_registration_store.dart';
import 'package:fit_track_360/features/auth/domain/auth_messages.dart';
import 'package:fit_track_360/features/auth/domain/email_verification.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeUser extends Fake implements User {
  _FakeUser({this.emailVerified = false});

  @override
  final String uid = 'uid-ana';

  @override
  final String email = 'ana@test.com';

  @override
  bool emailVerified;

  /// Valor que toma [emailVerified] tras `reload()`.
  bool verifiedOnServer = false;
  Object? sendError;

  int sendCalls = 0;
  int reloadCalls = 0;
  int deleteCalls = 0;
  final forcedTokens = <bool>[];
  String? displayNameSet;

  @override
  Future<void> updateDisplayName(String? displayName) async =>
      displayNameSet = displayName;

  @override
  Future<void> sendEmailVerification([ActionCodeSettings? settings]) async {
    sendCalls++;
    final error = sendError;
    if (error != null) throw error;
  }

  @override
  Future<void> reload() async {
    reloadCalls++;
    emailVerified = verifiedOnServer;
  }

  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async {
    forcedTokens.add(forceRefresh);
    return 'id-token';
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
  _FakeFirebaseAuth(this.user);

  final _FakeUser user;
  bool signedIn = false;
  int signOutCalls = 0;

  @override
  User? get currentUser => signedIn ? user : null;

  @override
  Future<UserCredential> createUserWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    signedIn = true;
    return _FakeCredential(user);
  }

  @override
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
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

class _SeqRandom implements Random {
  int _next = 1;

  @override
  int nextInt(int max) => _next++ % max;

  @override
  bool nextBool() => false;

  @override
  double nextDouble() => 0;
}

const _profile = AuthUser(
  id: 'u1',
  email: 'ana@test.com',
  username: 'ana_01',
  displayName: 'Ana',
  firebaseUid: 'uid-ana',
);

const _pendingAna = PendingRegistration(
  uid: 'uid-ana',
  username: 'ana_01',
  displayName: 'Ana',
  privacyNoticeVersion: '2',
);

class _Harness {
  _Harness({bool emailVerified = false}) {
    user = _FakeUser(emailVerified: emailVerified);
    auth = _FakeFirebaseAuth(user);
    service = FirebaseAuthService(
      auth: auth,
      googleAuth: _NoGoogle(),
      pendingRegistrations: pending,
      random: _SeqRandom(),
      revokeSessionFn: ({required idToken}) async => revokeCalls++,
      syncSessionFn: ({required idToken}) async {
        sessionCalls++;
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
            registered.add(username);
            if (registerErrors.isNotEmpty) throw registerErrors.removeAt(0);
            return _profile;
          },
    );
  }

  late final _FakeUser user;
  late final _FakeFirebaseAuth auth;
  late final FirebaseAuthService service;
  final pending = InMemoryPendingRegistrationStore();
  Object? sessionError;
  final registerErrors = <Object>[];
  final registered = <String>[];
  int sessionCalls = 0;
  int revokeCalls = 0;

  Future<AuthUser> register() => service.register(
    email: 'ana@test.com',
    password: 'secreta123',
    username: 'ana_01',
    displayName: 'Ana',
    privacyConsent: true,
    privacyNoticeVersion: '2',
  );
}

const _emailNotVerified = AuthApiException(
  'Tu sesión expiró.',
  statusCode: 401,
  serverMessage: 'Verifica tu correo electrónico para continuar.',
  errorCode: emailNotVerifiedCode,
);

void main() {
  group('registro con correo y contraseña', () {
    test(
      'envía el correo de verificación y espera sin crear el perfil',
      () async {
        final h = _Harness();

        await expectLater(
          h.register(),
          throwsA(
            isA<EmailVerificationRequiredException>().having(
              (e) => e.email,
              'email',
              'ana@test.com',
            ),
          ),
        );

        expect(h.user.sendCalls, 1);
        expect(h.user.displayNameSet, 'Ana');
        expect(h.registered, isEmpty);
        expect(h.user.deleteCalls, 0);
        expect(h.auth.signedIn, isTrue);
        expect(h.pending.value?.username, 'ana_01');
        expect(h.pending.value?.privacyNoticeVersion, '2');
      },
    );

    test(
      'si no se puede enviar el correo, borra la cuenta recién creada',
      () async {
        final h = _Harness();
        h.user.sendError = FirebaseAuthException(code: 'too-many-requests');

        await expectLater(
          h.register(),
          throwsA(
            isA<AuthApiException>().having(
              (e) => e.message,
              'message',
              AuthMessages.tooManyRequests,
            ),
          ),
        );
        expect(h.user.deleteCalls, 1);
        expect(h.auth.signedIn, isFalse);
        expect(h.pending.value, isNull);
      },
    );
  });

  group('inicio de sesión', () {
    test(
      'con el correo sin verificar no llama a Nest y conserva la sesión',
      () async {
        final h = _Harness();

        await expectLater(
          h.service.login(email: 'ana@test.com', password: 'secreta123'),
          throwsA(isA<EmailVerificationRequiredException>()),
        );
        expect(h.sessionCalls, 0);
        expect(h.auth.signedIn, isTrue);
      },
    );

    test('con el correo verificado resuelve la sesión', () async {
      final h = _Harness(emailVerified: true);

      final user = await h.service.login(
        email: 'ana@test.com',
        password: 'secreta123',
      );
      expect(user.username, 'ana_01');
      expect(h.sessionCalls, 1);
      expect(h.registered, isEmpty);
    });

    test('con un registro pendiente verificado crea el perfil', () async {
      final h = _Harness(emailVerified: true);
      await h.pending.save(_pendingAna);

      await h.service.login(email: 'ana@test.com', password: 'secreta123');
      expect(h.registered, ['ana_01']);
      expect(h.sessionCalls, 0);
      expect(h.pending.value, isNull);
    });

    test('un 401 EMAIL_NOT_VERIFIED de Nest lleva a verificar', () async {
      final h = _Harness(emailVerified: true)..sessionError = _emailNotVerified;

      await expectLater(
        h.service.login(email: 'ana@test.com', password: 'secreta123'),
        throwsA(isA<EmailVerificationRequiredException>()),
      );
    });
  });

  group('«Verifica tu correo»', () {
    test(
      'refreshVerification recarga y solo fuerza token si ya verificó',
      () async {
        final h = _Harness();
        h.auth.signedIn = true;

        expect(await h.service.refreshVerification(), isFalse);
        expect(h.user.reloadCalls, 1);
        expect(h.user.forcedTokens, isEmpty);

        h.user.verifiedOnServer = true;
        expect(await h.service.refreshVerification(), isTrue);
        expect(h.user.reloadCalls, 2);
        expect(h.user.forcedTokens, [true]);
      },
    );

    test('completeSignIn crea el perfil pendiente con sufijo si el usuario se ocupó', () async {
      final h = _Harness(emailVerified: true)
        ..registerErrors.add(
          const AuthApiException(
            'Ese nombre de usuario ya está en uso.',
            statusCode: 409,
            serverMessage: 'El usuario ya esta registrado',
          ),
        );
      h.auth.signedIn = true;
      await h.pending.save(_pendingAna);

      await h.service.completeSignIn();
      expect(h.registered, hasLength(2));
      expect(h.registered.first, 'ana_01');
      expect(h.registered.last, startsWith('ana_01_'));
      expect(h.pending.value, isNull);
    });

    test('completeSignIn usa la sesión si el perfil ya existía', () async {
      final h = _Harness(emailVerified: true)
        ..registerErrors.add(
          const AuthApiException(
            'Esta cuenta ya está registrada.',
            statusCode: 409,
            serverMessage: 'La cuenta Firebase ya esta registrada',
          ),
        );
      h.auth.signedIn = true;
      await h.pending.save(_pendingAna);

      await h.service.completeSignIn();
      expect(h.sessionCalls, 1);
      expect(h.pending.value, isNull);
    });

    test('reenviar usa sendEmailVerification de Firebase', () async {
      final h = _Harness();
      h.auth.signedIn = true;

      await h.service.sendVerificationEmail();
      expect(h.user.sendCalls, 1);
    });

    test(
      '«Usar otra cuenta» borra la cuenta sin perfil creada en el registro',
      () async {
        final h = _Harness();
        h.auth.signedIn = true;
        await h.pending.save(_pendingAna);

        await h.service.useAnotherAccount();
        expect(h.user.deleteCalls, 1);
        expect(h.auth.signedIn, isFalse);
        expect(h.pending.value, isNull);
      },
    );

    test(
      '«Usar otra cuenta» no borra una cuenta que no viene del registro',
      () async {
        final h = _Harness();
        h.auth.signedIn = true;

        await h.service.useAnotherAccount();
        expect(h.user.deleteCalls, 0);
        expect(h.revokeCalls, 1);
        expect(h.auth.signedIn, isFalse);
      },
    );
  });
}
