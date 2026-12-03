import 'package:flutter/material.dart';

import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_radii.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/tokens/app_typography.dart';
import '../../../auth/data/auth_api.dart';
import 'dashboard_block_shell.dart';

/// Modelo visual para la última métrica corporal en el dashboard.
class DashboardMetricData {
  const DashboardMetricData({
    required this.weightValue,
    required this.unit,
    required this.recordedAtLabel,
    required this.deltaLabel,
  });

  final String weightValue;
  final String unit;
  final String recordedAtLabel;
  final String deltaLabel;

  static const DashboardMetricData preview = DashboardMetricData(
    weightValue: '74.2',
    unit: 'kg',
    recordedAtLabel: 'Hace 2 días · 17 nov',
    deltaLabel: '-0.4 kg respecto al registro anterior',
  );
}

/// Bloque de última métrica corporal registrada (peso y fecha).
class DashboardMetricCard extends StatelessWidget {
  const DashboardMetricCard({
    super.key,
    this.status = DashboardBlockStatus.data,
    this.data = DashboardMetricData.preview,
    this.onRetry,
    this.errorMessage = apiNetworkErrorMessage,
    this.onRegisterMetric,
  });

  final DashboardBlockStatus status;
  final DashboardMetricData data;
  final VoidCallback? onRetry;

  /// Motivo de la falla con el texto del glosario (QA-16, N-03); el título
  /// del bloque ya dice qué no se pudo cargar.
  final String errorMessage;

  /// Lleva a Progreso para registrar la primera métrica corporal.
  final VoidCallback? onRegisterMetric;

  @override
  Widget build(BuildContext context) {
    return DashboardBlockShell(
      title: 'Última métrica',
      icon: Icons.monitor_weight_outlined,
      status: status,
      loadingMessage: 'Cargando tu última métrica…',
      emptyTitle: 'Sin mediciones',
      emptyMessage: 'Sin mediciones registradas todavía. Registra tu peso para seguir tu avance.',
      errorMessage: errorMessage,
      onRetry: onRetry,
      emptyActionLabel: 'Registrar peso',
      onEmptyAction: onRegisterMetric,
      skeletonLines: 2,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(data.weightValue, style: AppTypography.metricValue),
                    const SizedBox(width: AppSpacing.xxs),
                    Flexible(
                      child: Text(
                        data.unit,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.cardTitle.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  data.deltaLabel,
                  style: AppTypography.caption.copyWith(letterSpacing: 0),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.option),
                color: AppColors.glassTileFill,
                border: Border.all(color: AppColors.glassBorder),
              ),
              child: Text(
                data.recordedAtLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.meta.copyWith(color: AppColors.zinc200),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
