import 'package:flutter/material.dart';

import '../../../../core/widgets/remote_state_views.dart';
import '../../../../design_system/components/glass_surface.dart';
import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_radii.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/tokens/app_typography.dart';

/// Estados visuales soportados por cada bloque del dashboard.
enum DashboardBlockStatus { loading, data, empty, error }

/// Contenedor Liquid Glass reutilizable para los bloques del dashboard.
///
/// Conserva el título del bloque en todos los estados y resuelve `loading`,
/// `empty` y `error` con las vistas comunes de UX-03 (`RemoteLoadingView`,
/// `RemoteEmptyView` y `RemoteErrorView`, variante compacta), sin acoplarse a
/// llamadas de red ni a ViewModels.
class DashboardBlockShell extends StatelessWidget {
  const DashboardBlockShell({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.status = DashboardBlockStatus.data,
    this.trailing,
    this.loadingMessage = 'Cargando…',
    this.emptyTitle = 'Sin registros todavía',
    this.emptyMessage = 'Aún no hay datos registrados.',
    this.errorTitle = 'No se pudo cargar',
    this.errorMessage = 'No pudimos cargar este bloque.',
    this.onRetry,
    this.emptyActionLabel,
    this.onEmptyAction,
    this.skeletonLines = 3,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final DashboardBlockStatus status;
  final Widget? trailing;
  final String loadingMessage;
  final String emptyTitle;
  final String emptyMessage;
  final String errorTitle;
  final String errorMessage;
  final VoidCallback? onRetry;

  /// Acción del estado vacío; como en `RemoteEmptyView`, el botón solo se
  /// muestra si hay etiqueta y callback.
  final String? emptyActionLabel;
  final VoidCallback? onEmptyAction;
  final int skeletonLines;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      padding: const EdgeInsets.all(AppSpacing.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadii.nps),
                  color: AppColors.skeletonFill,
                  border: Border.all(color: AppColors.glassBorder),
                ),
                child: Icon(icon, size: 18, color: AppColors.accentSilver),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: Text(title, style: AppTypography.sectionTitle)),
              if (trailing != null && status == DashboardBlockStatus.data)
                trailing!,
            ],
          ),
          const SizedBox(height: AppSpacing.base),
          switch (status) {
            DashboardBlockStatus.loading => RemoteLoadingView(
              message: loadingMessage,
              skeletonLines: skeletonLines,
              compact: true,
            ),
            DashboardBlockStatus.empty => RemoteEmptyView(
              title: emptyTitle,
              message: emptyMessage,
              icon: icon,
              actionLabel: emptyActionLabel,
              onAction: onEmptyAction,
              compact: true,
            ),
            DashboardBlockStatus.error => RemoteErrorView(
              title: errorTitle,
              message: errorMessage,
              onRetry: onRetry,
              compact: true,
            ),
            DashboardBlockStatus.data => child,
          },
        ],
      ),
    );
  }
}
