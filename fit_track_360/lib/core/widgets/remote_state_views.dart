import 'package:flutter/material.dart';

import '../../design_system/components/glass_surface.dart';
import '../../design_system/components/primary_button.dart';
import '../../design_system/components/secondary_button.dart';
import '../../design_system/components/status_banner.dart';
import '../../design_system/tokens/app_colors.dart';
import '../../design_system/tokens/app_radii.dart';
import '../../design_system/tokens/app_spacing.dart';
import '../../design_system/tokens/app_typography.dart';
import '../async_state.dart';

// Contrato de estados remotos (UX-03, #223).
//
// Toda pantalla o sección que pinte datos del API resuelve su
// [AsyncState] con estas vistas, nunca con un `CircularProgressIndicator`
// suelto ni con estados propios:
//
// - **loading** → [RemoteLoadingView] (o [RemoteLoadingIndicator] dentro de
//   un elemento pequeño, como la miniatura de una foto).
// - **empty** → [RemoteEmptyView], con CTA opcional.
// - **error sin datos** → [RemoteErrorView] con «Reintentar».
// - **error al recargar con datos** → `RemoteErrorView(compact: true)`
//   encima de los datos, que se conservan.
// - **data** → el contenido de la pantalla.
//
// Las tres vistas comparten [AppRadii.state]. La variante `compact` es para
// secciones dentro de una pantalla (Progreso, dashboard).

/// Indicador de carga monocromo del DS (20 dp, trazo 2.2, blanco).
///
/// Úsalo solo dentro de elementos pequeños; para una pantalla o sección
/// usa [RemoteLoadingView].
class RemoteLoadingIndicator extends StatelessWidget {
  const RemoteLoadingIndicator({
    super.key,
    this.size = 20,
    this.semanticLabel = 'Cargando',
  });

  final double size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CircularProgressIndicator(
        strokeWidth: 2.2,
        color: AppColors.accentWhite,
        semanticsLabel: semanticLabel,
      ),
    );
  }
}

/// Vista visual de carga remota con indicador monocromo y bloques skeleton
/// estilo Liquid Glass dark. No realiza llamadas de red ni maneja sesiones.
class RemoteLoadingView extends StatelessWidget {
  const RemoteLoadingView({
    super.key,
    this.message = 'Cargando…',
    this.showSkeleton = true,
    this.skeletonLines = 3,
    this.compact = false,
  });

  final String message;
  final bool showSkeleton;
  final int skeletonLines;

  /// Variante para secciones: menos relleno.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      liveRegion: true,
      label: message,
      child: GlassSurface(
        radius: AppRadii.state,
        padding: EdgeInsets.all(compact ? AppSpacing.base : AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                // El mensaje ya se anuncia en el contenedor.
                const RemoteLoadingIndicator(semanticLabel: null),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    message,
                    style: AppTypography.cardTitle.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            if (showSkeleton && skeletonLines > 0) ...[
              SizedBox(height: compact ? AppSpacing.sm : AppSpacing.base),
              for (var i = 0; i < skeletonLines; i++) ...[
                if (i > 0) const SizedBox(height: AppSpacing.sm),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: i == skeletonLines - 1 ? 0.65 : 1,
                  child: Container(
                    height: i == 0 ? 18 : 14,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadii.badge),
                      color: AppColors.skeletonFill,
                      border: Border.all(color: AppColors.glassDivider),
                    ),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// Vista visual de estado vacio reutilizable bajo el look Liquid Glass dark.
class RemoteEmptyView extends StatelessWidget {
  const RemoteEmptyView({
    super.key,
    this.title = 'Sin contenido todavía',
    this.message = 'Cuando haya registros aparecerán aquí.',
    this.icon = Icons.inbox_outlined,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  final String title;
  final String? message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Variante para secciones: menos relleno e ícono más pequeño.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final well = compact ? 40.0 : 48.0;
    return GlassSurface(
      radius: AppRadii.state,
      padding: EdgeInsets.all(compact ? AppSpacing.base : AppSpacing.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: well,
            height: well,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.skeletonFill,
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: Icon(icon, color: AppColors.zinc200, size: 22),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTypography.emptyStateTitle,
          ),
          if (message != null && message!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xxs),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: AppTypography.body.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: AppSpacing.base),
            PrimaryButton(label: actionLabel!, onPressed: onAction),
          ],
        ],
      ),
    );
  }
}

/// Vista visual de error remoto con variante danger del DS y CTA opcional
/// de reintento.
///
/// Con `compact: true` el «Reintentar» va compacto a la derecha: es la forma
/// del error inline cuando ya hay datos en pantalla y falla la recarga.
class RemoteErrorView extends StatelessWidget {
  const RemoteErrorView({
    super.key,
    this.title = 'No se pudo cargar',
    this.message = 'Ocurrió un problema al obtener los datos.',
    this.retryLabel = 'Reintentar',
    this.onRetry,
    this.icon = Icons.error_outline_rounded,
    this.compact = false,
    this.retrySemanticLabel,
  });

  final String title;
  final String message;
  final String retryLabel;
  final VoidCallback? onRetry;

  /// Etiqueta para el lector de pantalla del «Reintentar» compacto cuando
  /// el texto visible no basta (p. ej. «Reintentar carga de ejercicios»).
  final String? retrySemanticLabel;
  final IconData icon;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final retry = onRetry;
    return StatusBanner(
      variant: StatusBannerVariant.danger,
      radius: AppRadii.state,
      icon: icon,
      title: title,
      message: message,
      action: retry != null && !compact
          ? PrimaryButton(label: retryLabel, onPressed: retry)
          : null,
      trailing: retry != null && compact
          ? SecondaryButton(
              label: retryLabel,
              semanticLabel: retrySemanticLabel,
              size: SecondaryButtonSize.compact,
              onPressed: retry,
            )
          : null,
    );
  }
}

/// Conecta un [AsyncState] con las vistas visuales compartidas de carga,
/// vacío y error, manteniendo el render desacoplado de red y sesión.
class AsyncStateView<T> extends StatelessWidget {
  const AsyncStateView({
    super.key,
    required this.state,
    required this.dataBuilder,
    this.loadingMessage = 'Cargando…',
    this.emptyTitle = 'Sin contenido todavía',
    this.emptyMessage = 'Cuando haya registros aparecerán aquí.',
    this.emptyIcon = Icons.inbox_outlined,
    this.emptyActionLabel,
    this.onEmptyAction,
    this.errorTitle = 'No se pudo cargar',
    this.errorMessage = 'Ocurrió un problema al obtener los datos.',
    this.retryLabel = 'Reintentar',
    this.onRetry,
    this.loadingBuilder,
    this.emptyBuilder,
    this.errorBuilder,
    this.compact = false,
  });

  final AsyncState<T> state;
  final Widget Function(T data) dataBuilder;
  final String loadingMessage;
  final String emptyTitle;
  final String? emptyMessage;
  final IconData emptyIcon;
  final String? emptyActionLabel;
  final VoidCallback? onEmptyAction;
  final String errorTitle;
  final String errorMessage;
  final String retryLabel;
  final VoidCallback? onRetry;
  final Widget Function()? loadingBuilder;
  final Widget Function()? emptyBuilder;
  final Widget Function(Object error, StackTrace? stackTrace)? errorBuilder;

  /// Usa las variantes compactas (secciones dentro de una pantalla).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return state.when(
      loading: () =>
          loadingBuilder?.call() ??
          RemoteLoadingView(message: loadingMessage, compact: compact),
      data: dataBuilder,
      empty: () =>
          emptyBuilder?.call() ??
          RemoteEmptyView(
            title: emptyTitle,
            message: emptyMessage,
            icon: emptyIcon,
            actionLabel: emptyActionLabel,
            onAction: onEmptyAction,
            compact: compact,
          ),
      error: (error, stackTrace) =>
          errorBuilder?.call(error, stackTrace) ??
          RemoteErrorView(
            title: errorTitle,
            message: errorMessage,
            retryLabel: retryLabel,
            onRetry: onRetry,
            compact: compact,
          ),
    );
  }
}
