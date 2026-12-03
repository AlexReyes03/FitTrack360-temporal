import 'dart:async';

import 'package:fit_track_360/core/network/api_client.dart';
import 'package:fit_track_360/core/network/remote_error_message.dart';
import 'package:fit_track_360/features/auth/data/auth_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

/// QA-16 (N-03): la misma falla se explica igual en todas las pestañas, con
/// el texto del glosario (§4).
void main() {
  test('sin red, tiempo de espera o un error desconocido: «No se pudo '
      'conectar…»', () {
    for (final error in <Object?>[
      http.ClientException('Connection refused'),
      TimeoutException('lento'),
      Exception('sin backend'),
      null,
    ]) {
      expect(remoteErrorMessage(error), apiNetworkErrorMessage);
    }
  });

  test('un error del API conserva su mensaje ya mapeado', () {
    expect(
      remoteErrorMessage(const AuthApiException(apiUnavailableMessage)),
      apiUnavailableMessage,
    );
  });

  test('la sesión expirada usa su texto del glosario', () {
    expect(
      remoteErrorMessage(const SessionExpiredException()),
      apiSessionExpiredMessage,
    );
  });

  test('nunca devuelve el texto técnico del error', () {
    final message = remoteErrorMessage(
      http.ClientException('SocketException: Connection refused (OS 61)'),
    );
    expect(message, isNot(contains('Socket')));
    expect(message, endsWith('.'));
  });
}
