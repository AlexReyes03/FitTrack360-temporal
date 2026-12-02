import 'dart:math' as math;

import 'package:flutter/material.dart';

/// [PopScope] que, al bloquear la salida, avisa también con el gesto de
/// borde de iOS.
///
/// Con `PopScope(canPop: false)` Flutter desactiva el gesto de deslizar desde
/// el borde izquierdo en iOS (`ModalRoute.popGestureEnabled`), así que
/// `onPopInvokedWithResult` nunca se llama y la pantalla se queda bloqueada
/// sin aviso. Mientras [canPop] es `false`, este widget detecta ese gesto en
/// la franja del borde y llama a [onBlockedPop], igual que el botón atrás.
/// Con [canPop] en `true` no intercepta nada y el gesto nativo regresa.
class GuardedPopScope extends StatelessWidget {
  const GuardedPopScope({
    super.key,
    required this.canPop,
    required this.onBlockedPop,
    required this.child,
    this.guardEdgeSwipe = true,
  });

  final bool canPop;

  /// Se llama cuando la persona intenta salir y la salida está bloqueada
  /// (botón atrás del sistema, `maybePop` o gesto de borde en iOS).
  final VoidCallback onBlockedPop;

  final Widget child;

  /// Si el gesto de borde de iOS también avisa. En una pestaña raíz no hay a
  /// dónde volver y, sin cambios, el gesto no hace nada; con cambios debe
  /// seguir sin hacer nada (`false`), y solo el botón atrás del sistema avisa.
  final bool guardEdgeSwipe;

  /// Mismo ancho mínimo que el gesto de `CupertinoPageRoute`.
  static const double edgeWidth = 20;

  /// Distancia horizontal mínima para considerar que fue un gesto de volver.
  static const double minSwipeDistance = 48;

  static bool _usesEdgeSwipe(TargetPlatform platform) =>
      platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;

  @override
  Widget build(BuildContext context) {
    final guardEdge =
        guardEdgeSwipe && !canPop && _usesEdgeSwipe(Theme.of(context).platform);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final padding = MediaQuery.paddingOf(context);
    final width = math.max(rtl ? padding.right : padding.left, edgeWidth);
    return PopScope<Object?>(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onBlockedPop();
      },
      // El hijo siempre ocupa la misma posición para no perder su estado
      // cuando cambia [canPop].
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          child,
          if (guardEdge)
            PositionedDirectional(
              start: 0,
              top: 0,
              bottom: 0,
              width: width,
              child: _EdgeSwipeDetector(rtl: rtl, onSwipe: onBlockedPop),
            ),
        ],
      ),
    );
  }
}

class _EdgeSwipeDetector extends StatefulWidget {
  const _EdgeSwipeDetector({required this.rtl, required this.onSwipe});

  final bool rtl;
  final VoidCallback onSwipe;

  @override
  State<_EdgeSwipeDetector> createState() => _EdgeSwipeDetectorState();
}

class _EdgeSwipeDetectorState extends State<_EdgeSwipeDetector> {
  double _distance = 0;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const Key('guarded-pop-edge'),
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => _distance = 0,
      onHorizontalDragUpdate: (details) {
        final delta = details.primaryDelta ?? 0;
        _distance += widget.rtl ? -delta : delta;
      },
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        final forward = widget.rtl ? -velocity : velocity;
        if (_distance >= GuardedPopScope.minSwipeDistance || forward > 300) {
          widget.onSwipe();
        }
        _distance = 0;
      },
    );
  }
}
