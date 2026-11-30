import 'dart:convert';

import 'package:fit_track_360/features/auth/data/auth_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

http.Response _json(int status, Object body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  group('apiErrorMessage: nunca muestra texto crudo del backend', () {
    test('conserva mensajes en español pensados para la persona usuaria', () {
      expect(
        apiErrorMessage(_json(404, {'message': 'Rutina no encontrada'})),
        'Rutina no encontrada',
      );
      expect(
        apiErrorMessage(
          _json(400, {'message': 'Uno o más ejercicios no existen'}),
        ),
        'Uno o más ejercicios no existen',
      );
    });

    test('5xx siempre usa el mensaje genérico en español', () {
      for (final body in [
        {'message': 'Internal server error'},
        {'message': 'Error interno del servidor'},
        {'message': 'Firebase Admin no configurado'},
      ]) {
        expect(apiErrorMessage(_json(500, body)), apiUnavailableMessage);
      }
      expect(
        apiErrorMessage(http.Response('<html>Bad gateway</html>', 502)),
        apiUnavailableMessage,
      );
    });

    test('mensajes por defecto de Nest en inglés se traducen por status', () {
      expect(
        apiErrorMessage(_json(404, {'message': 'Cannot GET /api/v1/x'})),
        apiNotFoundMessage,
      );
      expect(
        apiErrorMessage(_json(403, {'message': 'Forbidden resource'})),
        apiForbiddenMessage,
      );
      expect(
        apiErrorMessage(
          _json(429, {'message': 'ThrottlerException: Too Many Requests'}),
        ),
        apiTooManyRequestsMessage,
      );
      expect(
        apiErrorMessage(_json(400, {'message': 'Bad Request'})),
        apiValidationMessage,
      );
    });

    test('errores de validación con nombres de campo no llegan a la UI', () {
      expect(
        apiErrorMessage(
          _json(400, {
            'message': ['measuredAt no puede ser una fecha futura'],
          }),
        ),
        apiValidationMessage,
      );
      expect(
        apiErrorMessage(
          _json(400, {'message': 'property foo should not exist'}),
        ),
        apiValidationMessage,
      );
      expect(
        apiErrorMessage(
          _json(400, {'message': 'bodyFatPercent debe estar entre 0 y 100'}),
        ),
        apiValidationMessage,
      );
    });

    test('401 siempre pide volver a iniciar sesión', () {
      for (final message in [
        'Token requerido',
        'Token invalido',
        'Usuario sin firebaseUid',
        'Unauthorized',
      ]) {
        expect(
          apiErrorMessage(_json(401, {'message': message})),
          apiSessionExpiredMessage,
        );
      }
    });

    test('otros status sin mensaje útil tienen un texto en español', () {
      expect(apiErrorMessage(http.Response('', 413)), apiFileTooLargeMessage);
      expect(
        apiErrorMessage(http.Response('', 415)),
        apiUnsupportedFileMessage,
      );
      expect(apiErrorMessage(http.Response('', 408)), apiTimeoutMessage);
      expect(apiErrorMessage(http.Response('', 409)), apiConflictMessage);
      expect(apiErrorMessage(http.Response('', 418)), apiGenericErrorMessage);
    });

    test('los mensajes de respaldo están en español y terminan en punto', () {
      for (final message in [
        apiUnavailableMessage,
        apiNotFoundMessage,
        apiForbiddenMessage,
        apiTooManyRequestsMessage,
        apiValidationMessage,
        apiSessionExpiredMessage,
        apiFileTooLargeMessage,
        apiUnsupportedFileMessage,
        apiTimeoutMessage,
        apiConflictMessage,
        apiGenericErrorMessage,
      ]) {
        expect(message, endsWith('.'));
        expect(message[0], message[0].toUpperCase());
      }
    });
  });

  group('rawApiMessage', () {
    test('devuelve el texto del backend solo para clasificar', () {
      expect(
        rawApiMessage(_json(401, {'message': 'Usuario no sincronizado'})),
        'Usuario no sincronizado',
      );
      expect(
        rawApiMessage(
          _json(400, {
            'message': ['a', 'b'],
          }),
        ),
        'a b',
      );
      expect(rawApiMessage(http.Response('no json', 500)), isNull);
    });
  });

  group('classifyAuthApiFailure usa el texto del backend, no el de UI', () {
    test('401 no sincronizado aunque el mensaje visible sea genérico', () {
      const error = AuthApiException(
        apiSessionExpiredMessage,
        statusCode: 401,
        serverMessage: 'Usuario no sincronizado',
      );
      expect(classifyAuthApiFailure(error), AuthApiFailure.notSynced);
    });

    test('409 de username con o sin acento', () {
      for (final text in [
        'El usuario ya esta registrado',
        'El usuario ya está registrado',
      ]) {
        final error = AuthApiException(
          apiConflictMessage,
          statusCode: 409,
          serverMessage: text,
        );
        expect(classifyAuthApiFailure(error), AuthApiFailure.usernameTaken);
      }
    });
  });
}
