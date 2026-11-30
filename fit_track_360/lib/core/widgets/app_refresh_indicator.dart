import 'package:flutter/material.dart';

import '../../design_system/tokens/app_colors.dart';

/// Pull-to-refresh del DS (UX-03, #223) para listas remotas.
///
/// Envuelve a [RefreshIndicator] con el acento monocromo: trazo blanco sobre
/// `bg.mid`. El [child] debe ser desplazable con
/// [AlwaysScrollableScrollPhysics] para que el gesto funcione aunque la lista
/// sea corta. Para estados que no se desplazan (carga, vacío, error) envuélvelos
/// en [PullToRefreshFill].
///
/// [onRefresh] debe ser la recarga del ViewModel que **conserva** los datos
/// visibles: si falla, la pantalla muestra el error inline y no vacía la
/// lista.
class AppRefreshIndicator extends StatelessWidget {
  const AppRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
  });

  final RefreshCallback onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      color: AppColors.accentWhite,
      backgroundColor: AppColors.bgMid,
      strokeWidth: 2.2,
      semanticsLabel: 'Actualizar',
      child: child,
    );
  }
}

/// Hace desplazable (y, por tanto, «jalable») un estado que no lo es, y lo
/// centra en el alto disponible.
class PullToRefreshFill extends StatelessWidget {
  const PullToRefreshFill({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final minHeight = constraints.hasBoundedHeight
            ? (constraints.maxHeight - padding.vertical).clamp(
                0.0,
                double.infinity,
              )
            : 0.0;
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: padding,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Center(child: child),
          ),
        );
      },
    );
  }
}
