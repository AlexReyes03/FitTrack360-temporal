/// Regla pura para abrir una ruta interna ya validada (QA-09).
///
/// Las seis pestañas viven en ramas de `StatefulShellRoute` (ver
/// `router.dart`). Apilar con `push` una ruta de esas ramas desde una pantalla
/// fuera del shell (Notificaciones) crea un segundo shell con las mismas
/// llaves de página y Flutter falla con
/// `'!keyReservation.contains(key)'`. Esas rutas se abren con `go`, que
/// cambia de rama; las rutas que viven fuera del shell sí se apilan.
library;

/// Raíces de las ramas del shell, en el orden de la barra inferior. Debe
/// coincidir con las ramas de `StatefulShellRoute` en `router.dart` (lo
/// verifica `test/app/internal_route_navigation_router_test.dart`).
const appShellTabRoutes = <String>[
  '/app',
  '/app/entrenamientos',
  '/app/comidas',
  '/app/ejercicios',
  '/app/progreso',
  '/app/perfil',
];

/// Pantallas anidadas dentro de una rama del shell (`:id` = un segmento
/// cualquiera). También deben coincidir con `router.dart`.
const appShellNestedRoutes = <String>[
  '/app/entrenamientos/:id',
  '/app/ejercicios/:id',
  '/app/progreso/comparar',
  '/app/progreso/enviar',
];

/// Cómo se abre una ruta interna.
enum InternalRouteKind {
  /// Raíz de una pestaña o pantalla anidada en su rama (p. ej.
  /// `/app/entrenamientos/:id`): se navega con `go`, que cambia de rama.
  tab,

  /// Pantalla fuera del shell (`/app/notificaciones`, `/app/rutinas`,
  /// `/app/comidas/buscar`…): se apila con `push` para conservar el regreso.
  stacked,
}

/// Clasifica [route] (un path interno sin query, como el que devuelve
/// `resolveInternalRoute`).
InternalRouteKind internalRouteKind(String route) {
  if (appShellTabRoutes.contains(route)) return InternalRouteKind.tab;
  final segments = route.split('/');
  for (final pattern in appShellNestedRoutes) {
    if (_matches(pattern.split('/'), segments)) return InternalRouteKind.tab;
  }
  return InternalRouteKind.stacked;
}

bool _matches(List<String> pattern, List<String> segments) {
  if (pattern.length != segments.length) return false;
  for (var i = 0; i < pattern.length; i++) {
    final expected = pattern[i];
    if (expected.startsWith(':')) {
      if (segments[i].isEmpty) return false;
    } else if (expected != segments[i]) {
      return false;
    }
  }
  return true;
}
