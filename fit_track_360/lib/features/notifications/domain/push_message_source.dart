import 'push_deep_link.dart';

/// Fuente de mensajes push ya normalizados.
///
/// La implementación real envuelve `firebase_messaging`; las pruebas usan
/// fakes. Debe degradar sin lanzar cuando Firebase no esté disponible.
abstract interface class PushMessageSource {
  /// Mensajes recibidos con la app en primer plano (`onMessage`).
  Stream<PushPayload> get onForegroundMessage;

  /// Toques en la notificación del sistema con la app en segundo plano
  /// (`onMessageOpenedApp`).
  Stream<PushPayload> get onMessageOpenedApp;

  /// Mensaje que abrió la app desde terminada (`getInitialMessage`); null si
  /// la app no se abrió desde un push.
  Future<PushPayload?> getInitialMessage();
}
