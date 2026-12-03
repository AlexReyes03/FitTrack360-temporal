import 'package:flutter/material.dart';

import '../../../../core/widgets/remote_state_views.dart';
import '../../../../design_system/components/glass_surface.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/tokens/app_typography.dart';
import '../state/progress_view_state.dart';

/// Contenedor Liquid Glass reutilizable para las secciones de Progreso.
///
/// Conserva el título de la sección en todos los estados y resuelve
/// `loading`, `empty` y `error` con las vistas comunes de UX-03
/// (`RemoteLoadingView`, `RemoteEmptyView` y `RemoteErrorView`, variante
/// compacta), igual que los bloques de Inicio.
class ProgressSectionShell extends StatelessWidget {
  const ProgressSectionShell({
    super.key,
    required this.title,
    required this.status,
    required this.child,
    this.subtitle,
    this.trailing,
    this.loadingMessage = 'Cargando…',
    this.emptyTitle = 'Sin datos todavía',
    this.emptyDescription = 'Cuando registres tu avance, aparecerá aquí.',
    this.emptyIcon = Icons.insights_outlined,
    this.emptyActionLabel,
    this.onEmptyAction,
    this.errorTitle = 'No se pudo cargar',
    this.errorMessage = 'No se pudo cargar esta sección.',
    this.onRetry,
    this.skeletonLines = 3,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final ProgressSectionStatus status;
  final Widget child;
  final String loadingMessage;
  final String emptyTitle;
  final String emptyDescription;
  final IconData emptyIcon;
  final String? emptyActionLabel;
  final VoidCallback? onEmptyAction;
  final String errorTitle;
  final String errorMessage;
  final VoidCallback? onRetry;
  final int skeletonLines;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      padding: const EdgeInsets.all(AppSpacing.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(title, style: AppTypography.sectionTitle),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: AppSpacing.hairline),
                      Text(subtitle!, style: AppTypography.caption),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: AppSpacing.xs),
                trailing!,
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.base),
          switch (status) {
            ProgressSectionStatus.loading => RemoteLoadingView(
              message: loadingMessage,
              skeletonLines: skeletonLines,
              compact: true,
            ),
            ProgressSectionStatus.data => child,
            ProgressSectionStatus.empty => RemoteEmptyView(
              title: emptyTitle,
              message: emptyDescription,
              icon: emptyIcon,
              actionLabel: emptyActionLabel,
              onAction: onEmptyAction,
              compact: true,
            ),
            ProgressSectionStatus.error => RemoteErrorView(
              title: errorTitle,
              message: errorMessage,
              onRetry: onRetry,
              compact: true,
            ),
          },
        ],
      ),
    );
  }
}
