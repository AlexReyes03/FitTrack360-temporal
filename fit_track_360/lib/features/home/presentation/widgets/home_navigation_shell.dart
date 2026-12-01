import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../design_system/components/app_snack_bar.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/widgets/app_background.dart';
import 'glass_bottom_nav_bar.dart';

/// Shell visual reutilizable con fondo fijo Liquid Glass, slots de banner,
/// cabecera, cuerpo, pie opcional y barra inferior. Sin acoplamiento a
/// GoRouter ni sesion.
class HomeNavigationShell extends StatefulWidget {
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
  State<HomeNavigationShell> createState() => _HomeNavigationShellState();
}

class _HomeNavigationShellState extends State<HomeNavigationShell> {
  final GlobalKey _bottomBarKey = GlobalKey();

  /// Alto que la barra inferior tapa por encima del área segura (QA-03): los
  /// avisos de `showAppSnackBar` flotan por encima en vez de taparla. El
  /// SnackBar flotante ya respeta el área segura inferior por su cuenta, así
  /// que aquí se descuenta para no sumarla dos veces.
  double _bottomBarObstruction() {
    final box = _bottomBarKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !mounted) return 0;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    return math.max(0, box.size.height - safeBottom);
  }

  @override
  Widget build(BuildContext context) {
    final shellHasRouteBelow =
        ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    return AppSnackBarInsets(
      bottomObstruction: _bottomBarObstruction,
      child: Scaffold(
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
                    ?widget.topBanner,
                    ?widget.header,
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
                          child: Semantics(container: true, child: widget.body),
                        ),
                      ),
                    ),
                    ?widget.footer,
                    GlassBottomNavBar(
                      key: _bottomBarKey,
                      destinations: widget.destinations,
                      selectedIndex: widget.selectedIndex,
                      onDestinationSelected: widget.onDestinationSelected,
                    ),
                  ],
                ),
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
