import 'package:flutter/material.dart';

import '../../../../design_system/components/secondary_button.dart';
import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_radii.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/tokens/app_typography.dart';
import '../../../auth/data/auth_api.dart';
import 'dashboard_block_shell.dart';

/// Modelo visual para el bloque de sesión de entrenamiento en el dashboard.
class DashboardSessionData {
  const DashboardSessionData({
    required this.title,
    required this.relativeDate,
    required this.summary,
    required this.ctaLabel,
    this.notes,
  });

  /// Rutina, primer ejercicio o «Sesión de entrenamiento» (QA-10).
  final String title;

  /// Notas de la sesión; se muestran recortadas bajo el título.
  final String? notes;
  final String relativeDate;
  final String summary;
  final String ctaLabel;

  static const DashboardSessionData preview = DashboardSessionData(
    title: 'Tren superior · Fuerza',
    relativeDate: 'Hoy · 7:30',
    summary: '5 ejercicios · 18 series completadas',
    ctaLabel: 'Abrir entrenamiento',
  );
}

/// Bloque de sesión de hoy o última sesión registrada.
class DashboardSessionCard extends StatelessWidget {
  const DashboardSessionCard({
    super.key,
    this.status = DashboardBlockStatus.data,
    this.data = DashboardSessionData.preview,
    this.onRetry,
    this.errorMessage = apiNetworkErrorMessage,
    this.onPrimaryAction,
  });

  final DashboardBlockStatus status;
  final DashboardSessionData data;
  final VoidCallback? onRetry;

  /// Motivo de la falla con el texto del glosario (QA-16, N-03); el título
  /// del bloque ya dice qué no se pudo cargar.
  final String errorMessage;
  final VoidCallback? onPrimaryAction;

  @override
  Widget build(BuildContext context) {
    return DashboardBlockShell(
      title: 'Sesión de entrenamiento',
      icon: Icons.fitness_center_outlined,
      status: status,
      loadingMessage: 'Cargando tu último entrenamiento…',
      emptyTitle: 'Sin entrenamientos',
      emptyMessage: 'Aún no tienes sesiones registradas. Inicia un entrenamiento para ver tu actividad.',
      errorMessage: errorMessage,
      onRetry: onRetry,
      emptyActionLabel: 'Iniciar entrenamiento',
      onEmptyAction: onPrimaryAction,
      skeletonLines: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.option),
              color: AppColors.glassTileFill,
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        data.title,
                        key: const Key('dashboard-session-title'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.sectionTitle,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs,
                        vertical: AppSpacing.xxs,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                        color: AppColors.neutralFill,
                        border: Border.all(color: AppColors.glassBorder),
                      ),
                      child: Text(
                        data.relativeDate,
                        style: AppTypography.micro.copyWith(
                          color: AppColors.zinc200,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  ],
                ),
                if (data.notes case final notes?) ...[
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    notes,
                    key: const Key('dashboard-session-notes'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.meta,
                  ),
                ],
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  data.summary,
                  style: AppTypography.caption.copyWith(letterSpacing: 0),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: Alignment.centerRight,
            child: SecondaryButton(
              label: data.ctaLabel,
              icon: Icons.play_arrow_rounded,
              size: SecondaryButtonSize.compact,
              onPressed: onPrimaryAction,
            ),
          ),
        ],
      ),
    );
  }
}
