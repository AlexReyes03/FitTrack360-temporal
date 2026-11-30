/// Resolución pura de deep-links de push (NOTIF-FE-03.3).
///
/// No depende de Firebase ni de go_router: recibe el `data` del mensaje FCM y
/// devuelve una ruta interna segura. El contrato del backend
/// (`NotificationPushService.buildData`) es `notificationId`, `type` y,
/// opcionalmente, `targetRoute`; todos los valores llegan como string.
library;

/// Destino seguro cuando el payload no trae ruta o trae una desconocida.
const pushFallbackRoute = '/app/notificaciones';

/// Rutas del router a las que un push puede llevar sin parámetros.
const pushWhitelistedRoutes = <String>{
  '/app',
  '/app/notificaciones',
  '/app/perfil',
  '/app/entrenamientos',
  '/app/comidas',
  '/app/progreso',
  '/app/ejercicios',
  '/app/rutinas',
};

/// Alias que el backend ya persiste en `Notification.targetRoute` (plantillas
/// de recordatorio) y que no coinciden con el path real del router.
const pushRouteAliases = <String, String>{
  '/app/entrenamiento': '/app/entrenamientos',
  '/app/nutricion': '/app/comidas',
};

/// Rutas de detalle con un solo segmento `:id`.
const pushDetailParents = <String>{
  '/app/entrenamientos',
  '/app/ejercicios',
  '/app/rutinas',
};

final _safeId = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

/// Datos útiles de un mensaje push, ya normalizados.
class PushPayload {
  const PushPayload({
    this.notificationId,
    this.type,
    this.targetRoute,
    this.title,
    this.body,
  });

  /// Construye el payload desde `RemoteMessage.data`. Nunca lanza: valores
  /// vacíos o que no son string quedan en null.
  factory PushPayload.fromData(
    Map<String, dynamic> data, {
    String? title,
    String? body,
  }) {
    return PushPayload(
      notificationId: _text(data['notificationId']),
      type: _text(data['type']),
      targetRoute: _text(data['targetRoute']),
      title: _text(title),
      body: _text(body),
    );
  }

  final String? notificationId;

  /// Tipo del backend (`NEW_LOGIN`, `PASSWORD_CHANGED`, `REMINDER`, `SYSTEM`).
  final String? type;

  /// Ruta cruda del payload; resolverla con [resolvePushTargetRoute].
  final String? targetRoute;
  final String? title;
  final String? body;

  static String? _text(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

/// Devuelve la ruta interna equivalente a [raw] si está en la whitelist, o
/// null si es desconocida o malformada. Descarta query y fragmento.
String? resolveInternalRoute(String? raw) {
  if (raw == null) return null;
  var path = raw.trim();
  if (path.isEmpty || !path.startsWith('/') || path.startsWith('//')) {
    return null;
  }
  final cut = path.indexOf(RegExp(r'[?#]'));
  if (cut >= 0) path = path.substring(0, cut);
  if (path.length > 1 && path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }

  path = pushRouteAliases[path] ?? path;
  if (pushWhitelistedRoutes.contains(path)) return path;

  final slash = path.lastIndexOf('/');
  if (slash <= 0) return null;
  final parent =
      pushRouteAliases[path.substring(0, slash)] ?? path.substring(0, slash);
  final id = path.substring(slash + 1);
  if (pushDetailParents.contains(parent) && _safeId.hasMatch(id)) {
    return '$parent/$id';
  }
  return null;
}

/// Ruta a la que se navega al abrir el push: la de [payload] si es válida o
/// el centro de notificaciones como destino seguro.
String resolvePushTargetRoute(PushPayload payload) =>
    resolveInternalRoute(payload.targetRoute) ?? pushFallbackRoute;

/// Destino guardado mientras no hay sesión o la app sigue en el splash.
class PendingDeepLink {
  const PendingDeepLink({required this.route, this.notificationId});

  final String route;
  final String? notificationId;
}
