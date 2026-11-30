import 'package:flutter/material.dart';

import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/widgets/app_background.dart';
import 'glass_bottom_nav_bar.dart';

/// Shell visual reutilizable con fondo fijo Liquid Glass, slots de banner,
/// cabecera, cuerpo, pie opcional y barra inferior. Sin acoplamiento a
/// GoRouter ni sesion.
class HomeNavigationShell extends StatelessWidget {
  const HomeNavigationShell({
    super.key,
    required this.body,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    this.topBanner,
    this.header,
    this.footer,
  });

  final Widget? topBanner;
  final Widget? header;
  final Widget body;
  final Widget? footer;
  final List<GlassNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  /// Indica si el [context] vive dentro de [HomeNavigationShell].
  ///
  /// Permite a las vistas de pestaña evitar un segundo [AppBackground] y
  /// compactar su espaciado superior al compartir el header del shell.
  static bool isEmbedded(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<_HomeNavigationShellScope>() !=
        null;
  }

  /// Si la vista en [context] debe ofrecer «Volver».
  ///
  /// Solo cuenta rutas que quedan *debajo* de la vista: en su propio navigator
  /// o, para una pestaña, debajo del shell. Los diálogos y hojas inferiores
  /// abiertos *encima* no cuentan; `context.canPop()` sí los contaba y la
  /// flecha aparecía detrás del scrim al reconstruirse la vista.
  static bool canGoBack(BuildContext context) {
    if (ModalRoute.of(context)?.impliesAppBarDismissal ?? false) return true;
    return context
            .dependOnInheritedWidgetOfExactType<_HomeNavigationShellScope>()
            ?.shellHasRouteBelow ??
        false;
  }

  @override
  Widget build(BuildContext context) {
    final shellHasRouteBelow =
        ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AppBackground(
        child: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSpacing.contentMaxWidth,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ?topBanner,
                  ?header,
                  Expanded(
                    child: _HomeNavigationShellScope(
                      shellHasRouteBelow: shellHasRouteBelow,
                      // El shell ya absorbe el inset superior y la barra
                      // inferior absorbe el inferior.
                      child: MediaQuery.removePadding(
                        context: context,
                        removeTop: true,
                        removeBottom: true,
                        // El navigator anidado de cada pestaña pinta un
                        // `ModalBarrier`, cuyo `BlockSemantics` borraba del
                        // árbol de accesibilidad todo lo pintado antes en el
                        // mismo contenedor: el header con el logo y la campana
                        // no llegaban a VoiceOver (#256). Un contenedor propio
                        // limita ese bloqueo al cuerpo.
                        child: Semantics(container: true, child: body),
                      ),
                    ),
                  ),
                  ?footer,
                  GlassBottomNavBar(
                    destinations: destinations,
                    selectedIndex: selectedIndex,
                    onDestinationSelected: onDestinationSelected,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeNavigationShellScope extends InheritedWidget {
  const _HomeNavigationShellScope({
    required this.shellHasRouteBelow,
    required super.child,
  });

  /// Hay una ruta debajo del shell (p. ej. se abrió encima de otra página).
  final bool shellHasRouteBelow;

  @override
  bool updateShouldNotify(_HomeNavigationShellScope oldWidget) =>
      shellHasRouteBelow != oldWidget.shellHasRouteBelow;
}
