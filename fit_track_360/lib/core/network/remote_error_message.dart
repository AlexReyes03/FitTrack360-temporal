import '../../features/auth/data/auth_api.dart';
import 'api_client.dart';

/// Texto en español para la carga fallida de una pantalla con datos remotos
/// (glosario §4, QA-16 N-03).
///
/// Todas las pestañas lo usan como `message` de `RemoteErrorView`, así la
/// misma falla se explica igual en Inicio, Entrenamientos, Comidas, Progreso,
/// Notificaciones y Perfil:
/// - [AuthApiException]: ya trae el mensaje mapeado por status HTTP.
/// - Sesión expirada: la app ya redirige, pero el texto queda coherente.
/// - Cualquier otro (sin red, tiempo de espera, respuesta ilegible): «No se
///   pudo conectar. Revisa tu conexión e inténtalo de nuevo.», la misma
///   convención que ya seguían Entrenamientos, Ejercicios y Notificaciones.
///
/// Nunca devuelve el texto técnico del error.
String remoteErrorMessage(Object? error) => switch (error) {
  AuthApiException(:final message) => message,
  SessionExpiredException() => apiSessionExpiredMessage,
  _ => apiNetworkErrorMessage,
};
