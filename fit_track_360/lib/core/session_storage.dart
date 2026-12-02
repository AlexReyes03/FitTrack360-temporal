import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Señal global de invalidación de sesión.
///
/// Incrementa su valor cada vez que se limpia o expira la sesión (logout,
/// 401 sin refresh posible). Quien guarde estado por cuenta debe escucharla
/// para limpiarlo y evitar fugas entre cuentas.
final ValueNotifier<int> appSessionInvalidations = ValueNotifier<int>(0);

/// Marca la sesión como invalidada para que los listeners limpien su estado.
void notifySessionCleared() => appSessionInvalidations.value++;

/// Contrato de sesión: Bearer = ID token (Firebase en prod; fake/secure en tests).
abstract class SessionStorage {
  Future<String?> readAccessToken({bool forceRefresh = false});

  /// Obsoleto con Firebase Auth (1A). Las fakes pueden ignorarlo.
  Future<String?> readRefreshToken();

  /// Con Firebase la sesión vive en el SDK; este método es no-op o cache local.
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  });

  Future<void> clear();
}

/// Expone el uid del usuario con sesión activa, para comprobar que un 401
/// pertenece a la sesión actual antes de limpiarla (AUD-04).
///
/// Es opcional: si el almacenamiento no lo implementa, el cliente no puede
/// comparar cuentas y limpia la sesión como antes.
abstract interface class SessionUidProvider {
  String? get currentUid;
}

/// Indica si la sesión actual tiene el correo sin verificar (AUD-02).
///
/// Es opcional: si el almacenamiento no lo implementa, el router no exige la
/// verificación (pruebas con tokens fijos).
abstract interface class EmailVerificationStatusProvider {
  bool get emailVerificationPending;
}

/// Resultado de intentar renovar el ID token tras un 401 (AUD-04).
sealed class RefreshOutcome {
  const RefreshOutcome();

  /// Clasifica el resultado de `readAccessToken(forceRefresh: true)`.
  ///
  /// - Token no vacío → [RefreshRenewed].
  /// - Sin token (no hay usuario) → [RefreshSessionInvalid].
  factory RefreshOutcome.fromToken(String? token) =>
      token == null || token.isEmpty
      ? const RefreshSessionInvalid()
      : RefreshRenewed(token);

  /// Clasifica el error lanzado al renovar.
  ///
  /// Solo los códigos de Firebase que indican que la cuenta o el token ya no
  /// sirven ([invalidSessionCodes]) invalidan la sesión. Cualquier otro error
  /// (red, tiempo de espera, límite de peticiones o desconocido) es temporal:
  /// cerrar sesión por él haría perder la sesión con mala señal.
  factory RefreshOutcome.fromError(Object error) {
    if (error is FirebaseAuthException &&
        invalidSessionCodes.contains(error.code)) {
      return RefreshSessionInvalid(error);
    }
    return RefreshTemporaryFailure(error);
  }

  /// Códigos de [FirebaseAuthException] que significan sesión inválida.
  static const invalidSessionCodes = <String>{
    'user-not-found',
    'user-disabled',
    'user-token-expired',
    'invalid-user-token',
  };
}

/// El token se renovó; la petición puede reintentarse con [token].
final class RefreshRenewed extends RefreshOutcome {
  const RefreshRenewed(this.token);

  final String token;
}

/// La sesión ya no es válida (sin usuario, cuenta deshabilitada o token
/// revocado): hay que cerrar sesión.
final class RefreshSessionInvalid extends RefreshOutcome {
  const RefreshSessionInvalid([this.cause]);

  final Object? cause;
}

/// La renovación falló por red u otro error temporal: la sesión se conserva.
final class RefreshTemporaryFailure extends RefreshOutcome {
  const RefreshTemporaryFailure(this.cause);

  final Object cause;
}

/// Instancia usada por router y pantallas de producción.
/// En tests se sustituye inyectando fakes en widgets / ApiClient.
SessionStorage appSessionStorage = SecureSessionStorage();

/// Almacenamiento local (tests o migración). No es la fuente de verdad con Firebase.
class SecureSessionStorage implements SessionStorage {
  static const _accessTokenKey = 'access_token';
  static const _refreshTokenKey = 'refresh_token';

  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    await _storage.write(key: _accessTokenKey, value: accessToken);
    await _storage.write(key: _refreshTokenKey, value: refreshToken);
  }

  @override
  Future<String?> readAccessToken({bool forceRefresh = false}) =>
      _storage.read(key: _accessTokenKey);

  @override
  Future<String?> readRefreshToken() => _storage.read(key: _refreshTokenKey);

  @override
  Future<void> clear() async {
    await _storage.delete(key: _accessTokenKey);
    await _storage.delete(key: _refreshTokenKey);
    notifySessionCleared();
  }
}

/// Sesión respaldada por Firebase Auth (AUTH-01 / decisión 1A).
class FirebaseSessionStorage
    implements
        SessionStorage,
        SessionUidProvider,
        EmailVerificationStatusProvider {
  FirebaseSessionStorage({FirebaseAuth? auth})
    : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;

  @override
  String? get currentUid => _auth.currentUser?.uid;

  @override
  bool get emailVerificationPending {
    final user = _auth.currentUser;
    return user != null && !user.emailVerified;
  }

  @override
  Future<String?> readAccessToken({bool forceRefresh = false}) async {
    final user = _auth.currentUser;
    if (user == null) return null;
    return user.getIdToken(forceRefresh);
  }

  @override
  Future<String?> readRefreshToken() async => null;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    // La sesión la mantiene Firebase Auth; no se duplica en secure storage.
  }

  @override
  Future<void> clear() async {
    await _auth.signOut();
    notifySessionCleared();
  }
}
