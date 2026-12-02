import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../../features/auth/data/auth_api.dart';
import '../session_storage.dart';

/// La sesión ya no se puede renovar: el refresh del ID token falló.
class SessionExpiredException implements Exception {
  const SessionExpiredException();

  @override
  String toString() => apiSessionExpiredMessage;
}

/// La renovación del token falló por red u otro error temporal (AUD-04).
///
/// Es un [http.ClientException] para que la UI lo trate como cualquier otro
/// fallo de conexión (banner offline, estados remotos con «Reintentar»).
/// La sesión se conserva.
class TokenRefreshNetworkException extends http.ClientException {
  TokenRefreshNetworkException(this.cause)
    : super('No se pudo renovar la sesión por un problema de conexión.');

  /// Error original de la renovación.
  final Object cause;
}

/// Un 401 llegó para una sesión que ya no es la actual (p. ej. la respuesta
/// tardía de la cuenta A después de que inició sesión la cuenta B). No se
/// limpia la sesión ni se reintenta con el token de la cuenta actual.
class StaleSessionResponseException implements Exception {
  const StaleSessionResponseException();

  @override
  String toString() => 'La respuesta pertenece a una sesión anterior.';
}

/// Una renovación en curso, compartida por las peticiones que recibieron 401
/// mientras se resolvía. [clearing] asegura una sola limpieza de sesión.
class _RefreshFlight {
  _RefreshFlight(this.outcome);

  final Future<RefreshOutcome> outcome;
  Future<void>? clearing;
}

/// Cliente HTTP con Bearer (ID token Firebase). Ante 401 fuerza un refresh
/// del ID token y reintenta una vez.
///
/// Reglas de la renovación (AUD-04):
/// - Una sola renovación en curso por [SessionStorage], compartida entre
///   peticiones concurrentes y entre instancias de [ApiClient].
/// - Solo se cierra sesión si Firebase indica sesión inválida
///   ([RefreshSessionInvalid]) o si el reintento vuelve a dar 401. Un fallo
///   temporal lanza [TokenRefreshNetworkException] y conserva la sesión.
/// - Antes de renovar, reintentar o limpiar se comprueba que el uid del token
///   rechazado sea el del usuario actual; si no, [StaleSessionResponseException].
class ApiClient {
  final SessionStorage _storage;
  final http.Client _http;

  static final Expando<_RefreshFlight> _flights = Expando<_RefreshFlight>(
    'refreshFlight',
  );

  ApiClient({SessionStorage? storage, http.Client? httpClient})
    : _storage = storage ?? appSessionStorage,
      _http = httpClient ?? http.Client();

  Future<UserProfile> me() async {
    final response = await get('/api/v1/users/me');
    if (response.statusCode != 200) {
      throw AuthApiException(apiErrorMessage(response));
    }
    return UserProfile.fromJson(
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
    );
  }

  Future<http.Response> get(String path) => _send('GET', path);

  Future<http.Response> post(String path, {Object? body}) =>
      _send('POST', path, body: body);

  Future<http.Response> patch(String path, {Object? body}) =>
      _send('PATCH', path, body: body);

  Future<http.Response> delete(String path) => _send('DELETE', path);

  /// Multipart `file` (+ campos opcionales, p. ej. `metricId` / `mealId` en fotos).
  Future<http.Response> uploadFile(
    String path,
    File file, {
    Map<String, String>? fields,
  }) =>
      _withTokenRenewal((token) => _upload(path, file, token, fields: fields));

  Future<http.Response> _send(String method, String path, {Object? body}) =>
      _withTokenRenewal(
        (token) => _request(method, path, body: body, accessToken: token),
      );

  /// Envía con el token actual y, ante 401, renueva una vez y reintenta.
  Future<http.Response> _withTokenRenewal(
    Future<http.Response> Function(String? accessToken) send,
  ) async {
    final accessToken = await _storage.readAccessToken();
    final response = await send(accessToken);
    if (response.statusCode != 401) return response;

    _ensureCurrentSession(accessToken);
    final flight = _joinRefresh();
    final outcome = await flight.outcome;
    _ensureCurrentSession(accessToken);

    switch (outcome) {
      case RefreshTemporaryFailure(:final cause):
        throw TokenRefreshNetworkException(cause);
      case RefreshSessionInvalid():
        return _expireSession(flight);
      case RefreshRenewed(token: final renewed):
        final retried = await send(renewed);
        if (retried.statusCode != 401) return retried;
        _ensureCurrentSession(renewed);
        return _expireSession(flight);
    }
  }

  /// Lanza [StaleSessionResponseException] si [rejectedToken] es de otra
  /// cuenta distinta a la de la sesión actual. Si no se puede saber (token
  /// sin uid legible o almacenamiento sin [SessionUidProvider]) se asume que
  /// es la misma sesión, como antes de AUD-04.
  void _ensureCurrentSession(String? rejectedToken) {
    final storage = _storage;
    if (storage is! SessionUidProvider) return;
    final currentUid = (storage as SessionUidProvider).currentUid;
    final rejectedUid = uidFromIdToken(rejectedToken);
    if (currentUid == null || rejectedUid == null) return;
    if (currentUid != rejectedUid) {
      throw const StaleSessionResponseException();
    }
  }

  /// Une la petición a la renovación en curso o inicia una nueva.
  _RefreshFlight _joinRefresh() {
    final inFlight = _flights[_storage];
    if (inFlight != null) return inFlight;

    late final _RefreshFlight flight;
    flight = _RefreshFlight(
      _refresh().whenComplete(() {
        if (identical(_flights[_storage], flight)) _flights[_storage] = null;
      }),
    );
    _flights[_storage] = flight;
    return flight;
  }

  Future<RefreshOutcome> _refresh() async {
    try {
      final renewed = await _storage.readAccessToken(forceRefresh: true);
      return RefreshOutcome.fromToken(renewed);
    } catch (error) {
      return RefreshOutcome.fromError(error);
    }
  }

  /// Limpia la sesión una sola vez por renovación y lanza
  /// [SessionExpiredException].
  Future<Never> _expireSession(_RefreshFlight flight) async {
    await (flight.clearing ??= _clearSession());
    throw const SessionExpiredException();
  }

  Future<void> _clearSession() async {
    await _storage.clear();
    notifySessionCleared();
  }

  Future<http.Response> _request(
    String method,
    String path, {
    Object? body,
    String? accessToken,
  }) {
    final uri = Uri.parse('$apiBaseUrl$path');
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (accessToken != null) {
      headers['Authorization'] = 'Bearer $accessToken';
    }

    if (method == 'GET') {
      return _http.get(uri, headers: headers);
    }
    if (method == 'DELETE') {
      return _http.delete(uri, headers: headers);
    }
    if (method == 'PATCH') {
      return _http.patch(
        uri,
        headers: headers,
        body: body == null ? null : jsonEncode(body),
      );
    }
    return _http.post(
      uri,
      headers: headers,
      body: body == null ? null : jsonEncode(body),
    );
  }

  Future<http.Response> _upload(
    String path,
    File file,
    String? accessToken, {
    Map<String, String>? fields,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$apiBaseUrl$path'),
    );
    if (accessToken != null) {
      request.headers['Authorization'] = 'Bearer $accessToken';
    }
    if (fields != null && fields.isNotEmpty) {
      request.fields.addAll(fields);
    }
    request.files.add(
      await http.MultipartFile.fromPath(
        'file',
        file.path,
        contentType: await uploadContentType(file),
      ),
    );
    final streamed = await _http.send(request);
    return http.Response.fromStream(streamed);
  }

  /// Content type de la parte `file`. `POST /photos` rechaza (400) si no
  /// coincide con el formato real (jpeg/png/webp), así que se detecta por
  /// firma de bytes y, si no hay firma conocida, por extensión.
  @visibleForTesting
  static Future<MediaType> uploadContentType(File file) async {
    final head = await _readHead(file, 12);
    final bySignature = _imageMimeFromSignature(head);
    final mime = bySignature ?? _imageMimeFromExtension(file.path);
    if (mime == null) return MediaType('application', 'octet-stream');
    return MediaType.parse(mime);
  }

  static Future<List<int>> _readHead(File file, int length) async {
    final bytes = <int>[];
    await for (final chunk in file.openRead(0, length)) {
      bytes.addAll(chunk);
    }
    return bytes;
  }

  static String? _imageMimeFromSignature(List<int> b) {
    bool startsWith(List<int> sig, [int offset = 0]) {
      if (b.length < offset + sig.length) return false;
      for (var i = 0; i < sig.length; i++) {
        if (b[offset + i] != sig[i]) return false;
      }
      return true;
    }

    if (startsWith(const [0xFF, 0xD8, 0xFF])) return 'image/jpeg';
    if (startsWith(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
      return 'image/png';
    }
    if (startsWith(const [0x52, 0x49, 0x46, 0x46]) &&
        startsWith(const [0x57, 0x45, 0x42, 0x50], 8)) {
      return 'image/webp';
    }
    return null;
  }

  static String? _imageMimeFromExtension(String path) {
    final dot = path.lastIndexOf('.');
    if (dot < 0) return null;
    switch (path.substring(dot + 1).toLowerCase()) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
    }
    return null;
  }

  /// Uid de Firebase (`user_id`, o `sub`) del payload de un ID token JWT.
  /// Devuelve null si el token no es un JWT legible.
  @visibleForTesting
  static String? uidFromIdToken(String? token) {
    if (token == null) return null;
    final parts = token.split('.');
    if (parts.length != 3) return null;
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      if (payload is! Map<String, dynamic>) return null;
      final uid = payload['user_id'] ?? payload['sub'];
      return uid is String && uid.isNotEmpty ? uid : null;
    } on FormatException {
      return null;
    }
  }

  void dispose() {
    _http.close();
  }
}
