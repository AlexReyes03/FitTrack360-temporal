import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../domain/internal_route_navigation.dart';

/// Abre [route] (ya validada con la whitelist) según [internalRouteKind]:
/// `go` para pestañas del shell y sus pantallas anidadas, `push` para las
/// pantallas fuera del shell (QA-09).
void openInternalRoute(BuildContext context, String route) {
  switch (internalRouteKind(route)) {
    case InternalRouteKind.tab:
      context.go(route);
    case InternalRouteKind.stacked:
      context.push(route);
  }
}
