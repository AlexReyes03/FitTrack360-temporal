import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import 'push_notification_coordinator.dart';

/// [DeepLinkNavigator] sobre el [GoRouter] de la app. El redirect de sesión
/// del router sigue aplicando a cada `go`.
class GoRouterDeepLinkNavigator implements DeepLinkNavigator {
  GoRouterDeepLinkNavigator(this._router);

  final GoRouter _router;

  @override
  String get currentLocation {
    try {
      return _router.routerDelegate.currentConfiguration.uri.path;
    } catch (_) {
      return '';
    }
  }

  @override
  void go(String location) => _router.go(location);
}

/// Expone el [PushNotificationCoordinator] para que splash y login consuman
/// el destino pendiente de un push.
class PushNotificationsScope extends InheritedWidget {
  const PushNotificationsScope({
    super.key,
    required this.coordinator,
    required super.child,
  });

  final PushNotificationCoordinator coordinator;

  static PushNotificationCoordinator? maybeOf(BuildContext context) {
    return context
        .getInheritedWidgetOfExactType<PushNotificationsScope>()
        ?.coordinator;
  }

  /// Ruta a la que entrar con sesión: el destino pendiente del push o
  /// [fallback].
  static String takePendingRouteOr(BuildContext context, String fallback) =>
      maybeOf(context)?.takePendingRoute() ?? fallback;

  @override
  bool updateShouldNotify(PushNotificationsScope oldWidget) =>
      coordinator != oldWidget.coordinator;
}
