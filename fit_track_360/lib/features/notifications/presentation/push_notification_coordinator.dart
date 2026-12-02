import 'dart:async';

import '../domain/push_deep_link.dart';
import '../domain/push_message_source.dart';

/// Navegación mínima que necesita el coordinador (go_router en producción).
abstract interface class DeepLinkNavigator {
  /// Path actual; vacío si el router aún no resolvió la primera ruta.
  String get currentLocation;

  /// Siempre `go`, nunca `push` (QA-09): las pestañas viven en ramas del
  /// shell y `go` cambia de rama aunque haya pantallas apiladas encima.
  void go(String location);
}

/// Sincronización del centro de notificaciones ante un push.
abstract interface class PushInboxSync {
  /// Refresca badge y, si ya se cargó, la lista in-app.
  Future<void> refreshFromPush();

  /// Marca la notificación como leída en el backend y actualiza el badge.
  Future<void> markReadFromPush(String id);
}

const _authLocations = {'/login', '/register', '/forgot-password'};

/// Orquesta la recepción de push y el deep-link (NOTIF-FE-03).
///
/// - Primer plano: refresca badge/lista y emite [onForegroundNotice]; no
///   navega ni marca leído hasta que el usuario lo pida.
/// - Background / terminada: resuelve la ruta con la whitelist del dominio,
///   navega y marca el `notificationId` como leído.
/// - En el splash (o antes de la primera ruta) solo guarda el destino: el
///   splash lo consume con [takePendingRoute] al decidir a dónde ir.
/// - Sin sesión guarda el destino y manda a `/login`; el login lo consume al
///   entrar. Así el destino privado nunca se abre sin sesión.
class PushNotificationCoordinator {
  PushNotificationCoordinator({
    required this._source,
    required this._navigator,
    required this._inbox,
    required this._hasSession,
  });

  final PushMessageSource _source;
  final DeepLinkNavigator _navigator;
  final PushInboxSync _inbox;
  final Future<bool> Function() _hasSession;

  /// Aviso no intrusivo para mensajes en primer plano (SnackBar en la app).
  void Function(PushPayload payload)? onForegroundNotice;

  final List<StreamSubscription<PushPayload>> _subscriptions = [];
  bool _started = false;
  bool _disposed = false;
  PendingDeepLink? _pending;

  /// Destino guardado a la espera de splash o login.
  PendingDeepLink? get pending => _pending;

  /// Se suscribe a los streams y procesa el mensaje de arranque en frío.
  Future<void> start() async {
    if (_started || _disposed) return;
    _started = true;
    _subscriptions
      ..add(
        _source.onForegroundMessage.listen(
          _onForeground,
          onError: (Object _) {},
        ),
      )
      ..add(
        _source.onMessageOpenedApp.listen(
          (payload) => unawaited(openPayload(payload)),
          onError: (Object _) {},
        ),
      );

    PushPayload? initial;
    try {
      initial = await _source.getInitialMessage();
    } catch (_) {
      initial = null;
    }
    if (initial != null && !_disposed) await openPayload(initial);
  }

  /// Abre el destino de [payload] respetando splash y sesión.
  Future<void> openPayload(PushPayload payload) async {
    if (_disposed) return;
    final target = PendingDeepLink(
      route: resolvePushTargetRoute(payload),
      notificationId: payload.notificationId,
    );

    final location = _navigator.currentLocation;
    if (location.isEmpty || location == '/splash') {
      _pending = target;
      return;
    }

    if (!await _safeHasSession()) {
      if (_disposed) return;
      _pending = target;
      if (!_authLocations.contains(_navigator.currentLocation)) {
        _navigator.go('/login');
      }
      return;
    }

    if (_disposed) return;
    _pending = null;
    _navigator.go(target.route);
    _markRead(target.notificationId);
  }

  /// Consume el destino pendiente (una sola vez) y marca leído su aviso.
  /// Llamar solo cuando ya hay sesión (splash con token o login exitoso).
  String? takePendingRoute() {
    final pending = _pending;
    _pending = null;
    if (pending == null) return null;
    _markRead(pending.notificationId);
    return pending.route;
  }

  /// Descarta el destino pendiente (logout / cambio de cuenta).
  void clearPending() => _pending = null;

  Future<void> dispose() async {
    _disposed = true;
    _pending = null;
    final subscriptions = List.of(_subscriptions);
    _subscriptions.clear();
    for (final subscription in subscriptions) {
      try {
        await subscription.cancel();
      } catch (_) {
        // Best-effort.
      }
    }
  }

  void _onForeground(PushPayload payload) {
    if (_disposed) return;
    unawaited(_safe(_inbox.refreshFromPush));
    onForegroundNotice?.call(payload);
  }

  void _markRead(String? notificationId) {
    if (notificationId == null) return;
    unawaited(_safe(() => _inbox.markReadFromPush(notificationId)));
  }

  Future<bool> _safeHasSession() async {
    try {
      return await _hasSession();
    } catch (_) {
      return false;
    }
  }

  static Future<void> _safe(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      // Sin red: el badge se corrige en el siguiente refresh.
    }
  }
}
