import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../domain/push_deep_link.dart';
import '../domain/push_message_source.dart';

/// Handler de mensajes en segundo plano / app terminada (NOTIF-FE-03.2).
///
/// Debe ser top-level y no capturar `BuildContext`: corre en un isolate
/// aparte. El backend envía mensajes con bloque `notification`, así que el
/// sistema ya muestra el aviso; aquí no se navega ni se llama al API (sin
/// sesión ni router en ese isolate). La navegación ocurre al tocarlo, vía
/// `onMessageOpenedApp` o `getInitialMessage`.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {}

/// Registra [firebaseMessagingBackgroundHandler]. Llamar en `main` antes de
/// `runApp`; no lanza si la plataforma no soporta FCM.
void registerPushBackgroundHandler() {
  if (!_isSupportedPlatform) return;
  try {
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  } catch (_) {
    // Sin plugin nativo (tests, escritorio): no hay push que recibir.
  }
}

bool get _isSupportedPlatform =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// [PushMessageSource] sobre `firebase_messaging`.
///
/// Traduce `RemoteMessage` a [PushPayload] y degrada a streams vacíos cuando
/// Firebase no está inicializado o la plataforma no soporta FCM. Nunca
/// registra el contenido del mensaje.
class FirebasePushMessageSource implements PushMessageSource {
  FirebasePushMessageSource({FirebaseMessaging? messaging})
    : _messagingClient = messaging;

  final FirebaseMessaging? _messagingClient;

  FirebaseMessaging? get _instance {
    if (!_isSupportedPlatform) return null;
    if (_messagingClient != null) return _messagingClient;
    try {
      if (Firebase.apps.isEmpty) return null;
      return FirebaseMessaging.instance;
    } catch (_) {
      return null;
    }
  }

  @override
  Stream<PushPayload> get onForegroundMessage {
    if (_instance == null) return const Stream<PushPayload>.empty();
    try {
      return FirebaseMessaging.onMessage.map(toPushPayload);
    } catch (_) {
      return const Stream<PushPayload>.empty();
    }
  }

  @override
  Stream<PushPayload> get onMessageOpenedApp {
    if (_instance == null) return const Stream<PushPayload>.empty();
    try {
      return FirebaseMessaging.onMessageOpenedApp.map(toPushPayload);
    } catch (_) {
      return const Stream<PushPayload>.empty();
    }
  }

  @override
  Future<PushPayload?> getInitialMessage() async {
    final messaging = _instance;
    if (messaging == null) return null;
    try {
      final message = await messaging.getInitialMessage();
      return message == null ? null : toPushPayload(message);
    } catch (_) {
      return null;
    }
  }

  /// Mapeo `RemoteMessage` -> [PushPayload].
  static PushPayload toPushPayload(RemoteMessage message) {
    return PushPayload.fromData(
      message.data,
      title: message.notification?.title,
      body: message.notification?.body,
    );
  }
}
