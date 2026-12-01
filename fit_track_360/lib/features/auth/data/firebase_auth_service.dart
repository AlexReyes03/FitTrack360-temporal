import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';

import '../domain/auth_messages.dart';
import 'auth_api.dart';
import 'google_auth_gateway.dart';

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

typedef SyncRegisterFn = Future<AuthUser> Function({
  required String idToken,
  required String username,
  required String displayName,
  required bool privacyConsent,
  required String privacyNoticeVersion,
});

/// Auth remoto: Firebase Auth + sync Nest (AUTH-01 / AUTH-02 Google).
class FirebaseAuthService {
  FirebaseAuthService({
    FirebaseAuth? auth,
    GoogleAuthGateway? googleAuth,
    SyncSessionFn? syncSessionFn,
    SyncRegisterFn? syncRegisterFn,
    Random? random,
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
       _random = random ?? Random();

  final FirebaseAuth _auth;
  final GoogleAuthGateway _googleAuth;
  final SyncSessionFn _syncSession;
  final SyncRegisterFn _syncRegister;
  final Random _random;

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

  /// Alta con correo y contraseña.
  ///
  /// QA-06: si el correo ya existe en Firebase pero no tiene perfil en Nest
  /// (la cuenta se eliminó y el borrado de la identidad quedó pendiente), la
  /// misma contraseña demuestra que es su identidad y se recrea el perfil con
  /// el consentimiento de este registro, en vez de quedar atrapada entre «Ya
  /// existe una cuenta» y «No encontramos tu perfil».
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

    try {
      await credential.user?.updateDisplayName(displayName);
      final idToken = await _requireIdToken(forceRefresh: true);
      return await _syncRegister(
        idToken: idToken,
        username: username,
        displayName: displayName,
        privacyConsent: privacyConsent,
        privacyNoticeVersion: privacyNoticeVersion,
      );
    } catch (error) {
      // Evita huérfanos Firebase sin fila en Postgres.
      try {
        await credential.user?.delete();
      } catch (_) {}
      try {
        await _auth.signOut();
      } catch (_) {}
      rethrow;
    }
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
    try {
      final idToken = await _requireIdToken(forceRefresh: true);
      return await _syncSession(idToken: idToken);
    } catch (_) {
      // Sin perfil en Nest no queda una sesión de Firebase a medias: el
      // router la tomaría como sesión válida (QA-06).
      await _safeSignOut();
      rethrow;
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
      throw const AuthApiException(AuthMessages.emailAlreadyRegistered);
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

    return _registerGoogleProfile(
      idToken: idToken,
      email: email,
      displayName: displayName,
      privacyNoticeVersion: privacyNoticeVersion,
    );
  }

  Future<AuthUser> _registerGoogleProfile({
    required String idToken,
    required String email,
    required String displayName,
    required String privacyNoticeVersion,
  }) async {
    final base = _usernameFromEmail(email);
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
          case AuthApiFailure.emailTaken:
            throw const AuthApiException(googleEmailTakenMessage);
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
        await revokeRemoteSession(idToken: idToken);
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
