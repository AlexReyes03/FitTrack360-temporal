import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';

import '../domain/auth_messages.dart';
import '../domain/email_verification.dart';
import 'auth_api.dart';
import 'google_auth_gateway.dart';
import 'pending_registration_store.dart';

/// Client ID web de Firebase (OAuth). Se pasa con
/// `--dart-define=GOOGLE_WEB_CLIENT_ID=...` (no es un secret de service account).
const googleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

/// Login con Google sin User en Nest y sin consentimiento de privacidad.
const googleAccountNotLinkedMessage =
    'No hay una cuenta vinculada a este correo de Google. Toca «Crear cuenta», '
    'acepta el aviso de privacidad y continúa con Google.';

/// El correo de Google ya pertenece a otra cuenta de FitTrack360.
const googleEmailTakenMessage =
    'Este correo ya está registrado con otra cuenta de FitTrack360.';

/// Intentos de username con sufijo aleatorio tras la primera colision.
const googleUsernameRetryAttempts = 5;

typedef SyncSessionFn = Future<AuthUser> Function({required String idToken});

typedef RevokeSessionFn = Future<void> Function({required String idToken});

typedef SyncRegisterFn = Future<AuthUser> Function({
  required String idToken,
  required String username,
  required String displayName,
  required bool privacyConsent,
  required String privacyNoticeVersion,
});

/// Auth remoto: Firebase Auth + sync Nest (AUTH-01 / AUTH-02 Google).
///
/// AUD-02: el alta con correo y contraseña crea la cuenta de Firebase, envía
/// el correo de verificación y espera a que se verifique para crear el
/// perfil en Nest ([EmailVerificationRepository]).
class FirebaseAuthService implements EmailVerificationRepository {
  FirebaseAuthService({
    FirebaseAuth? auth,
    GoogleAuthGateway? googleAuth,
    SyncSessionFn? syncSessionFn,
    SyncRegisterFn? syncRegisterFn,
    Random? random,
    PendingRegistrationStore? pendingRegistrations,
    RevokeSessionFn? revokeSessionFn,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _googleAuth =
           googleAuth ??
           GoogleSignInGateway(
             serverClientId: googleWebClientId.isEmpty
                 ? null
                 : googleWebClientId,
           ),
       _syncSession = syncSessionFn ?? syncSession,
       _syncRegister = syncRegisterFn ?? syncRegister,
       _random = random ?? Random(),
       _pending = pendingRegistrations ?? SecurePendingRegistrationStore(),
       _revokeSession = revokeSessionFn ?? revokeRemoteSession;

  final FirebaseAuth _auth;
  final GoogleAuthGateway _googleAuth;
  final SyncSessionFn _syncSession;
  final SyncRegisterFn _syncRegister;
  final Random _random;
  final PendingRegistrationStore _pending;
  final RevokeSessionFn _revokeSession;

  User? get currentUser => _auth.currentUser;

  Future<String> _requireIdToken({bool forceRefresh = false}) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthApiException(AuthMessages.sessionInvalid);
    }
    final token = await user.getIdToken(forceRefresh);
    if (token == null || token.isEmpty) {
      throw const AuthApiException(AuthMessages.sessionInvalid);
    }
    return token;
  }

  /// Alta con correo y contraseña (AUTH-01 + AUD-02).
  ///
  /// Crea la cuenta de Firebase, guarda el registro pendiente y envía el
  /// correo de verificación. Termina con [EmailVerificationRequiredException]
  /// (no devuelve el perfil): Nest rechaza `/auth/register` hasta que el
  /// correo esté verificado, y el perfil se crea en [completeSignIn].
  ///
  /// QA-06: si el correo ya existe en Firebase pero no tiene perfil en Nest
  /// (la cuenta se eliminó y el borrado de la identidad quedó pendiente), la
  /// misma contraseña demuestra que es su identidad y se recrea el perfil con
  /// el consentimiento de este registro, en vez de quedar atrapada entre «Ya
  /// existe una cuenta» y «No encontramos tu perfil». Si esa identidad aún
  /// no verifica su correo, lleva a «Verifica tu correo» (QA-11).
  Future<AuthUser> register({
    required String email,
    required String password,
    required String username,
    required String displayName,
    required bool privacyConsent,
    required String privacyNoticeVersion,
  }) => _register(
    email: email,
    password: password,
    username: username,
    displayName: displayName,
    privacyConsent: privacyConsent,
    privacyNoticeVersion: privacyNoticeVersion,
    recoverOrphan: true,
  );

  Future<AuthUser> _register({
    required String email,
    required String password,
    required String username,
    required String displayName,
    required bool privacyConsent,
    required String privacyNoticeVersion,
    required bool recoverOrphan,
  }) async {
    UserCredential credential;
    try {
      credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      if (recoverOrphan && e.code == 'email-already-in-use') {
        return _recreateOrphanProfile(
          email: email,
          password: password,
          username: username,
          displayName: displayName,
          privacyConsent: privacyConsent,
          privacyNoticeVersion: privacyNoticeVersion,
        );
      }
      throw AuthApiException(_mapFirebaseError(e));
    }

    final user = credential.user;
    try {
      if (user == null) {
        throw const AuthApiException(AuthMessages.registerGeneric);
      }
      await user.updateDisplayName(displayName);
      await _pending.save(
        PendingRegistration(
          uid: user.uid,
          username: username,
          displayName: displayName,
          privacyNoticeVersion: privacyNoticeVersion,
        ),
      );
      await user.sendEmailVerification();
    } catch (error) {
      // Evita huérfanos Firebase sin fila en Postgres.
      await _pending.clear();
      try {
        await user?.delete();
      } catch (_) {}
      try {
        await _auth.signOut();
      } catch (_) {}
      if (error is FirebaseAuthException) {
        throw AuthApiException(_mapFirebaseError(error));
      }
      rethrow;
    }
    throw EmailVerificationRequiredException(email: user.email ?? email);
  }

  Future<AuthUser> login({
    required String email,
    required String password,
  }) async {
    try {
      await _auth.signInWithEmailAndPassword(email: email, password: password);
    } on FirebaseAuthException catch (e) {
      throw AuthApiException(_mapFirebaseError(e));
    }
    // AUD-02: con el correo sin verificar no se llama a Nest (respondería
    // 401); la sesión de Firebase se conserva para «Verifica tu correo».
    final user = _auth.currentUser;
    if (user != null && !user.emailVerified) {
      throw EmailVerificationRequiredException(email: user.email ?? email);
    }
    return _syncVerifiedUser();
  }

  @override
  String? get pendingEmail => _auth.currentUser?.email;

  @override
  Future<void> sendVerificationEmail() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthApiException(AuthMessages.sessionInvalid);
    }
    try {
      await user.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      throw AuthApiException(_mapFirebaseError(e));
    }
  }

  @override
  Future<bool> refreshVerification() async {
    final current = _auth.currentUser;
    if (current == null) {
      throw const AuthApiException(AuthMessages.sessionInvalid);
    }
    try {
      await current.reload();
      // `reload` actualiza `currentUser`; el objeto anterior puede quedar viejo.
      final user = _auth.currentUser ?? current;
      if (!user.emailVerified) return false;
      // El token en caché aún dice `email_verified: false`.
      await user.getIdToken(true);
      return true;
    } on FirebaseAuthException catch (e) {
      throw AuthApiException(_mapFirebaseError(e));
    }
  }

  @override
  Future<AuthUser> completeSignIn() => _syncVerifiedUser();

  @override
  Future<void> useAnotherAccount() async {
    final user = _auth.currentUser;
    final pending = user == null ? null : await _pending.read(user.uid);
    if (user != null && pending != null && pending.createdByRegistration) {
      // Cuenta creada en este registro y sin perfil: se borra para que el
      // correo (quizá mal escrito) quede libre. Una identidad que ya existía
      // (QA-11) no se borra.
      try {
        await user.delete();
      } catch (_) {}
    }
    await _pending.clear();
    await logout();
  }

  /// Sesión con correo verificado: crea el perfil pendiente del registro o
  /// resuelve el existente en Nest.
  Future<AuthUser> _syncVerifiedUser() async {
    final idToken = await _requireIdToken(forceRefresh: true);
    final uid = _auth.currentUser?.uid;
    final pending = uid == null ? null : await _pending.read(uid);
    if (pending != null) {
      try {
        final profile = await _registerProfile(
          idToken: idToken,
          username: pending.username,
          displayName: pending.displayName,
          privacyNoticeVersion: pending.privacyNoticeVersion,
        );
        await _pending.clear();
        return profile;
      } on AuthApiException catch (error) {
        _throwIfEmailNotVerified(error);
        if (classifyAuthApiFailure(error) !=
            AuthApiFailure.firebaseAccountTaken) {
          rethrow;
        }
        // El perfil ya existe (se creó antes); basta con la sesión.
        await _pending.clear();
      }
    }
    try {
      return await _syncSession(idToken: idToken);
    } on AuthApiException catch (error) {
      _throwIfEmailNotVerified(error);
      // Sin perfil en Nest no queda una sesión de Firebase a medias: el
      // router la tomaría como sesión válida (QA-06).
      await _safeSignOut();
      rethrow;
    }
  }

  void _throwIfEmailNotVerified(AuthApiException error) {
    if (classifyAuthApiFailure(error) == AuthApiFailure.emailNotVerified) {
      throw EmailVerificationRequiredException(email: pendingEmail);
    }
  }

  /// QA-06: el correo ya existe en Firebase. Si la contraseña coincide y la
  /// identidad no tiene perfil, crea el perfil con este consentimiento; si el
  /// servidor termina de borrar la identidad, vuelve a dar de alta el correo.
  /// Nunca borra la identidad existente.
  Future<AuthUser> _recreateOrphanProfile({
    required String email,
    required String password,
    required String username,
    required String displayName,
    required bool privacyConsent,
    required String privacyNoticeVersion,
  }) async {
    try {
      await _auth.signInWithEmailAndPassword(email: email, password: password);
    } on FirebaseAuthException {
      throw const AuthApiException(AuthMessages.emailRegisteredSignIn);
    }

    final existing = _auth.currentUser;
    if (existing != null && !existing.emailVerified) {
      return _resumeUnverifiedRegistration(
        user: existing,
        email: email,
        username: username,
        displayName: displayName,
        privacyNoticeVersion: privacyNoticeVersion,
      );
    }

    try {
      final idToken = await _requireIdToken(forceRefresh: true);
      AuthApiFailure? failure;
      try {
        await _syncSession(idToken: idToken);
      } on AuthApiException catch (error) {
        failure = classifyAuthApiFailure(error);
        if (failure != AuthApiFailure.notSynced &&
            failure != AuthApiFailure.accountDeleted) {
          rethrow;
        }
      }
      if (failure == null) {
        throw const AuthApiException(AuthMessages.accountAlreadyRegistered);
      }
      if (failure == AuthApiFailure.notSynced) {
        return await _syncRegister(
          idToken: idToken,
          username: username,
          displayName: displayName,
          privacyConsent: privacyConsent,
          privacyNoticeVersion: privacyNoticeVersion,
        );
      }
    } catch (_) {
      await _safeSignOut();
      rethrow;
    }

    // El servidor acaba de borrar la identidad pendiente: el correo está
    // libre y el alta sigue el flujo normal (sin volver a recuperar).
    await _safeSignOut();
    return _register(
      email: email,
      password: password,
      username: username,
      displayName: displayName,
      privacyConsent: privacyConsent,
      privacyNoticeVersion: privacyNoticeVersion,
      recoverOrphan: false,
    );
  }

  /// QA-11: el correo ya existe en Firebase sin verificar (p. ej. se registró,
  /// no verificó y reinstaló la app). Nest rechazaría la sesión con
  /// `EMAIL_NOT_VERIFIED`, así que en vez de dejar a la persona en el
  /// registro sin salida se guarda este registro como pendiente, se reenvía
  /// el correo y se lleva a «Verifica tu correo» con la sesión viva. La
  /// identidad ya existía: «Usar otra cuenta» no la borra.
  Future<AuthUser> _resumeUnverifiedRegistration({
    required User user,
    required String email,
    required String username,
    required String displayName,
    required String privacyNoticeVersion,
  }) async {
    try {
      await _pending.save(
        PendingRegistration(
          uid: user.uid,
          username: username,
          displayName: displayName,
          privacyNoticeVersion: privacyNoticeVersion,
          createdByRegistration: false,
        ),
      );
    } catch (_) {
      await _safeSignOut();
      rethrow;
    }
    try {
      await user.sendEmailVerification();
    } catch (_) {
      // P. ej. `too-many-requests` por un envío reciente: la pantalla de
      // verificación ofrece reenviar cuando pase la espera.
    }
    throw EmailVerificationRequiredException(email: user.email ?? email);
  }

  Future<void> _safeSignOut() async {
    try {
      await _auth.signOut();
    } catch (_) {}
  }

  /// Login / alta con Google (AUTH-02).
  ///
  /// [allowAutoRegister]: en registro (con aviso de privacidad aceptado) crea
  /// el User Nest si aún no existe. En login, si no hay User, deja un mensaje
  /// controlado sin inventar consentimiento.
  ///
  /// Cancelar el sheet de Google → [GoogleSignInCancelledException] (no fatal).
  /// Si algo falla tras crear el usuario Firebase en este flujo, se borra
  /// (igual que AUTH-01) para no dejar huérfanos sin fila en Postgres.
  Future<AuthUser> loginWithGoogle({
    bool allowAutoRegister = false,
    bool privacyConsent = false,
    String privacyNoticeVersion = '2',
  }) async {
    GoogleAuthTokens googleTokens;
    try {
      googleTokens = await _googleAuth.signIn();
    } on GoogleSignInFailure catch (e) {
      throw AuthApiException(e.message);
    }

    UserCredential credential;
    try {
      credential = await _auth.signInWithCredential(
        GoogleAuthProvider.credential(idToken: googleTokens.idToken),
      );
    } on FirebaseAuthException catch (e) {
      await _safeGoogleSignOut();
      throw AuthApiException(_mapFirebaseError(e));
    }

    final isNewFirebaseUser = credential.additionalUserInfo?.isNewUser ?? false;
    try {
      final idToken = await _requireIdToken(forceRefresh: true);
      return await _resolveGoogleUser(
        idToken: idToken,
        googleTokens: googleTokens,
        allowAutoRegister: allowAutoRegister,
        privacyConsent: privacyConsent,
        privacyNoticeVersion: privacyNoticeVersion,
      );
    } catch (_) {
      await _rollbackGoogleSession(
        deleteUser: isNewFirebaseUser ? credential.user : null,
      );
      rethrow;
    }
  }

  Future<AuthUser> _resolveGoogleUser({
    required String idToken,
    required GoogleAuthTokens googleTokens,
    required bool allowAutoRegister,
    required bool privacyConsent,
    required String privacyNoticeVersion,
  }) async {
    try {
      return await _syncSession(idToken: idToken);
    } on AuthApiException catch (error) {
      switch (classifyAuthApiFailure(error)) {
        case AuthApiFailure.notSynced:
          break;
        case AuthApiFailure.accountDeleted:
          throw const AuthApiException(AuthMessages.accountDeleted);
        case AuthApiFailure.emailTaken:
          throw const AuthApiException(googleEmailTakenMessage);
        default:
          rethrow;
      }
    }

    if (!allowAutoRegister || !privacyConsent) {
      throw const AuthApiException(googleAccountNotLinkedMessage);
    }

    final email =
        _nonEmpty(googleTokens.email) ?? _nonEmpty(_auth.currentUser?.email);
    if (email == null) {
      throw const AuthApiException(
        'Tu cuenta de Google no comparte un correo. Usa correo y contraseña.',
      );
    }
    final displayName =
        _nonEmpty(googleTokens.displayName) ??
        _nonEmpty(_auth.currentUser?.displayName) ??
        email.split('@').first;

    return _registerProfile(
      idToken: idToken,
      username: _usernameFromEmail(email),
      displayName: displayName,
      privacyNoticeVersion: privacyNoticeVersion,
      emailTakenMessage: googleEmailTakenMessage,
    );
  }

  /// Crea el perfil en Nest. Si [username] ya está en uso, reintenta con un
  /// sufijo aleatorio (Google y registro pendiente tras verificar el correo,
  /// cuando la persona ya no está en el formulario para cambiarlo).
  Future<AuthUser> _registerProfile({
    required String idToken,
    required String username,
    required String displayName,
    required String privacyNoticeVersion,
    String? emailTakenMessage,
  }) async {
    final base = username;
    final safeDisplayName = displayName.length > 80
        ? displayName.substring(0, 80)
        : displayName;
    AuthApiException? lastConflict;

    for (var attempt = 0; attempt <= googleUsernameRetryAttempts; attempt++) {
      final candidate = attempt == 0 ? base : _withRandomSuffix(base);
      try {
        return await _syncRegister(
          idToken: idToken,
          username: candidate,
          displayName: safeDisplayName,
          privacyConsent: true,
          privacyNoticeVersion: privacyNoticeVersion,
        );
      } on AuthApiException catch (error) {
        switch (classifyAuthApiFailure(error)) {
          case AuthApiFailure.usernameTaken:
            lastConflict = error;
            continue;
          case AuthApiFailure.emailTaken when emailTakenMessage != null:
            throw AuthApiException(emailTakenMessage);
          default:
            rethrow;
        }
      }
    }

    throw lastConflict ?? const AuthApiException(AuthMessages.registerGeneric);
  }

  Future<void> sendPasswordResetEmail({required String email}) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      // Misma UX: no enumerar si el correo existe.
      if (e.code == 'user-not-found' || e.code == 'invalid-email') {
        return;
      }
      throw AuthApiException(_mapFirebaseError(e));
    }
  }

  Future<void> logout() async {
    String? idToken;
    try {
      idToken = await _auth.currentUser?.getIdToken();
      if (idToken != null) {
        await _revokeSession(idToken: idToken);
      }
    } catch (_) {
      // La sesión local se limpia igual.
    } finally {
      await _safeGoogleSignOut();
      await _auth.signOut();
    }
  }

  Future<void> _rollbackGoogleSession({User? deleteUser}) async {
    if (deleteUser != null) {
      try {
        await deleteUser.delete();
      } catch (_) {}
    }
    await _safeGoogleSignOut();
    try {
      await _auth.signOut();
    } catch (_) {}
  }

  Future<void> _safeGoogleSignOut() async {
    try {
      await _googleAuth.signOut();
    } catch (_) {}
  }

  static String _usernameFromEmail(String email) {
    final local = email.split('@').first.toLowerCase();
    var cleaned = local.replaceAll(RegExp(r'[^a-z0-9_]'), '_');
    cleaned = cleaned.replaceAll(RegExp(r'_+'), '_');
    cleaned = cleaned.replaceAll(RegExp(r'^_|_$'), '');
    if (cleaned.length < 3) {
      cleaned = 'usr$cleaned';
    }
    if (cleaned.length > 24) {
      cleaned = cleaned.substring(0, 24);
    }
    return cleaned;
  }

  /// Sufijo `_NNNN` (4 digitos). RegisterDto: 3..30 chars, `[a-zA-Z0-9_]`.
  String _withRandomSuffix(String base) {
    final suffix = '_${1000 + _random.nextInt(9000)}';
    final maxBase = 30 - suffix.length;
    final trimmed = base.length > maxBase ? base.substring(0, maxBase) : base;
    return '$trimmed$suffix';
  }

  static String? _nonEmpty(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  /// Copy en español del código de Firebase; nunca `e.message` crudo.
  String _mapFirebaseError(FirebaseAuthException e) =>
      AuthMessages.forFirebaseCode(e.code);
}
