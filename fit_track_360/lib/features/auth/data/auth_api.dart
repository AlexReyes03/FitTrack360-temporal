import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/email_verification.dart';

const apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://10.0.2.2:3000',
);

/// Perfil sincronizado por Nest tras register/session (sin tokens propios).
class AuthUser {
  final String id;
  final String email;
  final String username;
  final String displayName;
  final String firebaseUid;

  const AuthUser({
    required this.id,
    required this.email,
    required this.username,
    required this.displayName,
    required this.firebaseUid,
  });

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: json['id'] as String,
      email: json['email'] as String,
      username: json['username'] as String,
      displayName: json['displayName'] as String,
      firebaseUid: json['firebaseUid'] as String,
    );
  }
}

/// Perfil del usuario autenticado (GET /users/me).
class UserProfile {
  final String id;
  final String email;
  final String username;
  final String displayName;
  final bool notificationsEnabled;

  /// Desfase UTC guardado en el API (A-13); null si la app aún no lo envía.
  final int? utcOffsetMinutes;

  const UserProfile({
    required this.id,
    required this.email,
    required this.username,
    required this.displayName,
    this.notificationsEnabled = false,
    this.utcOffsetMinutes,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final preferences = json['preferences'];
    final notificationsEnabled = preferences is Map<String, dynamic>
        ? preferences['notificationsEnabled'] == true
        : json['notificationsEnabled'] == true;
    final utcOffset = preferences is Map<String, dynamic>
        ? preferences['utcOffsetMinutes']
        : null;
    return UserProfile(
      id: json['id'] as String,
      email: json['email'] as String,
      username: json['username'] as String,
      displayName: json['displayName'] as String,
      notificationsEnabled: notificationsEnabled,
      utcOffsetMinutes: utcOffset is num ? utcOffset.toInt() : null,
    );
  }
}

// Mensajes de error de la API para la UI (glosario: docs/copy/glosario.md).
// Tono tú, oración completa con punto y, cuando aplica, qué hacer después.
const apiGenericErrorMessage = 'Algo salió mal. Inténtalo de nuevo.';
const apiNetworkErrorMessage =
    'No se pudo conectar. Revisa tu conexión e inténtalo de nuevo.';
const apiUnavailableMessage =
    'El servicio no está disponible por ahora. Inténtalo más tarde.';
const apiValidationMessage = 'Revisa los datos e inténtalo de nuevo.';
const apiSessionExpiredMessage = 'Tu sesión expiró. Vuelve a iniciar sesión.';
const apiForbiddenMessage = 'No tienes permiso para hacer esto.';
const apiNotFoundMessage = 'No encontramos lo que buscas.';
const apiTimeoutMessage = 'La solicitud tardó demasiado. Inténtalo de nuevo.';
const apiConflictMessage = 'Ya existe un registro con esos datos.';
const apiFileTooLargeMessage = 'El archivo es demasiado grande.';
const apiUnsupportedFileMessage = 'El formato del archivo no es compatible.';
const apiTooManyRequestsMessage =
    'Hiciste demasiados intentos. Espera un momento e inténtalo de nuevo.';

/// Texto crudo del backend (`message` de Nest). Solo para clasificar errores
/// o para registros técnicos: nunca se muestra tal cual en la UI.
String? rawApiMessage(http.Response response) {
  try {
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    final message = body is Map<String, dynamic> ? body['message'] : null;
    if (message is List) return message.map((m) => '$m').join(' ');
    if (message is String && message.trim().isNotEmpty) return message;
  } catch (_) {
    // Sin JSON útil.
  }
  return null;
}

/// `code` del cuerpo de error de Nest (`EMAIL_NOT_VERIFIED`, `UNAUTHORIZED`…).
/// Solo para clasificar; nunca se muestra.
String? rawApiCode(http.Response response) {
  try {
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    final code = body is Map<String, dynamic> ? body['code'] : null;
    if (code is String && code.trim().isNotEmpty) return code;
  } catch (_) {
    // Sin JSON útil.
  }
  return null;
}

/// Mensaje en español para mostrar a la persona usuaria ante una respuesta
/// de error de la API. Decide por status HTTP; solo conserva el texto del
/// backend cuando ya es una oración en español pensada para la UI (sin
/// nombres de campo ni textos por defecto de Nest en inglés).
String apiErrorMessage(http.Response response) =>
    userFacingApiMessage(response.statusCode, rawApiMessage(response));

/// Igual que [apiErrorMessage], a partir del status y el texto del backend.
String userFacingApiMessage(int statusCode, String? serverMessage) {
  if (statusCode >= 500) return apiUnavailableMessage;
  if (statusCode == 401) return apiSessionExpiredMessage;
  if (serverMessage != null && _isPresentable(serverMessage)) {
    return serverMessage;
  }
  return switch (statusCode) {
    400 || 422 => apiValidationMessage,
    403 => apiForbiddenMessage,
    404 => apiNotFoundMessage,
    408 => apiTimeoutMessage,
    409 => apiConflictMessage,
    413 => apiFileTooLargeMessage,
    415 => apiUnsupportedFileMessage,
    429 => apiTooManyRequestsMessage,
    _ => apiGenericErrorMessage,
  };
}

/// Nombres de campo en camelCase (`measuredAt`, `firebaseUid`).
final _camelCaseToken = RegExp(r'\b[a-z]+[A-Z][A-Za-z]*\b');

/// Palabras que delatan los mensajes por defecto de Nest/class-validator.
final _englishMarkers = RegExp(
  r'\b(the|must|should|cannot|not found|unauthorized|forbidden|bad request|'
  r'internal|server error|too many|request|exist|resource|property|'
  r'exception|invalid|required)\b',
  caseSensitive: false,
);

bool _isPresentable(String message) {
  final text = message.trim();
  if (text.isEmpty) return false;
  final first = text[0];
  final startsUpper =
      first == '¿' || first == '¡' || first != first.toLowerCase();
  return startsUpper &&
      !_camelCaseToken.hasMatch(text) &&
      !_englishMarkers.hasMatch(text);
}

Map<String, dynamic> _decodeBody(http.Response response) =>
    jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;

Map<String, String> _bearerHeaders(String idToken) => {
  'Content-Type': 'application/json',
  'Authorization': 'Bearer $idToken',
};

/// Crea el User en PostgreSQL tras el registro en Firebase Auth.
Future<AuthUser> syncRegister({
  required String idToken,
  required String username,
  required String displayName,
  required bool privacyConsent,
  required String privacyNoticeVersion,
}) async {
  final response = await http.post(
    Uri.parse('$apiBaseUrl/api/v1/auth/register'),
    headers: _bearerHeaders(idToken),
    body: jsonEncode({
      'username': username,
      'displayName': displayName,
      'privacyConsent': privacyConsent,
      'privacyNoticeVersion': privacyNoticeVersion,
    }),
  );
  if (response.statusCode != 201) {
    throw AuthApiException(
      apiErrorMessage(response),
      statusCode: response.statusCode,
      serverMessage: rawApiMessage(response),
      errorCode: rawApiCode(response),
    );
  }
  return AuthUser.fromJson(_decodeBody(response));
}

/// Resuelve el User existente tras login Firebase.
Future<AuthUser> syncSession({required String idToken}) async {
  final response = await http.post(
    Uri.parse('$apiBaseUrl/api/v1/auth/session'),
    headers: _bearerHeaders(idToken),
  );
  if (response.statusCode != 200) {
    throw AuthApiException(
      apiErrorMessage(response),
      statusCode: response.statusCode,
      serverMessage: rawApiMessage(response),
      errorCode: rawApiCode(response),
    );
  }
  return AuthUser.fromJson(_decodeBody(response));
}

Future<void> revokeRemoteSession({required String idToken}) async {
  final response = await http.post(
    Uri.parse('$apiBaseUrl/api/v1/auth/logout'),
    headers: _bearerHeaders(idToken),
  );
  if (response.statusCode != 200 && response.statusCode != 204) {
    throw AuthApiException(apiErrorMessage(response));
  }
}

Future<UserProfile> fetchMe({required String accessToken}) async {
  final response = await http.get(
    Uri.parse('$apiBaseUrl/api/v1/users/me'),
    headers: {'Authorization': 'Bearer $accessToken'},
  );
  if (response.statusCode != 200) {
    throw AuthApiException(apiErrorMessage(response));
  }
  return UserProfile.fromJson(_decodeBody(response));
}

class AuthApiException implements Exception {
  /// Texto en español listo para la UI.
  final String message;

  /// Status HTTP de Nest cuando el error viene de la API (null si es local).
  final int? statusCode;

  /// Texto crudo del backend, solo para clasificar el error (no se muestra).
  final String? serverMessage;

  /// `code` del cuerpo de error de Nest, solo para clasificar (AUD-02).
  final String? errorCode;

  const AuthApiException(
    this.message, {
    this.statusCode,
    this.serverMessage,
    this.errorCode,
  });

  @override
  String toString() => message;
}

/// Motivo de fallo de `/auth/session` o `/auth/register` relevante para el
/// flujo del cliente.
enum AuthApiFailure {
  /// 401 de session: el UID de Firebase no tiene User en Postgres.
  notSynced,

  /// 401 `EMAIL_NOT_VERIFIED` (AUD-02): el correo del token no está
  /// verificado. La app lleva a «Verifica tu correo».
  emailNotVerified,

  /// 401 de session (QA-06): la cuenta se eliminó y el servidor acaba de
  /// borrar también su identidad de Firebase; el correo quedó libre.
  accountDeleted,

  /// 401 por token inválido/expirado u otra causa de sesión.
  invalidSession,

  /// 409: el correo pertenece a otra cuenta.
  emailTaken,

  /// 409 de register: el username ya existe.
  usernameTaken,

  /// 409 de register: el UID de Firebase ya tiene User.
  firebaseAccountTaken,

  other,
}

/// Único punto que clasifica errores de la API de auth.
///
/// Decide por status HTTP (401 / 409). El texto solo desambigua dentro del
/// mismo status, porque Nest usa 401 tanto para "no sincronizado" como para
/// token inválido, y 409 para correo, username o UID duplicados
/// (ver `fit_track_api/src/auth/auth.service.ts`). Usa el texto crudo del
/// backend ([AuthApiException.serverMessage]) y tolera que traiga o no
/// acentos.
AuthApiFailure classifyAuthApiFailure(AuthApiException error) {
  final message = _withoutAccents(
    (error.serverMessage ?? error.message).toLowerCase(),
  );
  switch (error.statusCode) {
    case 401:
      if (error.errorCode == emailNotVerifiedCode) {
        return AuthApiFailure.emailNotVerified;
      }
      if (message.contains('no sincronizado')) return AuthApiFailure.notSynced;
      if (message.contains('cuenta eliminada')) {
        return AuthApiFailure.accountDeleted;
      }
      return AuthApiFailure.invalidSession;
    case 409:
      if (message.contains(_withoutAccents('usuario ya está registrado'))) {
        return AuthApiFailure.usernameTaken;
      }
      if (message.contains('firebase')) {
        return AuthApiFailure.firebaseAccountTaken;
      }
      return AuthApiFailure.emailTaken;
    default:
      return AuthApiFailure.other;
  }
}

String _withoutAccents(String text) => text
    .replaceAll('á', 'a')
    .replaceAll('é', 'e')
    .replaceAll('í', 'i')
    .replaceAll('ó', 'o')
    .replaceAll('ú', 'u');
