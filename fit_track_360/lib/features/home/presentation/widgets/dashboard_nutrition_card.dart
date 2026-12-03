import 'package:flutter/material.dart';

import '../../../../core/format/app_format.dart';
import '../../../../design_system/components/secondary_button.dart';
import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_radii.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/tokens/app_typography.dart';
import '../../../auth/data/auth_api.dart';
import 'dashboard_block_shell.dart';

/// Modelo visual para el bloque de nutrición diaria en el dashboard.
class DashboardNutritionData {
  const DashboardNutritionData({
    required this.consumedKcal,
    required this.targetKcal,
    required this.proteinGrams,
    required this.proteinTargetGrams,
    required this.carbsGrams,
    required this.carbsTargetGrams,
    required this.fatGrams,
    required this.fatTargetGrams,
  });

  final int consumedKcal;
  final int targetKcal;
  final int proteinGrams;
  final int proteinTargetGrams;
  final int carbsGrams;
  final int carbsTargetGrams;
  final int fatGrams;
  final int fatTargetGrams;

  static const DashboardNutritionData preview = DashboardNutritionData(
    consumedKcal: 1480,
    targetKcal: 2100,
    proteinGrams: 112,
    proteinTargetGrams: 150,
    carbsGrams: 148,
    carbsTargetGrams: 220,
    fatGrams: 46,
    fatTargetGrams: 65,
  );
}

/// Bloque de resumen diario de calorías y macronutrientes vs. meta.
class DashboardNutritionCard extends StatelessWidget {
  const DashboardNutritionCard({
    super.key,
    this.status = DashboardBlockStatus.data,
    this.data = DashboardNutritionData.preview,
    this.onRetry,
    this.errorMessage = apiNetworkErrorMessage,
    this.onOpenMeals,
  });

  final DashboardBlockStatus status;
  final DashboardNutritionData data;
  final VoidCallback? onRetry;

  /// Motivo de la falla con el texto del glosario (QA-16, N-03); el título
  /// del bloque ya dice qué no se pudo cargar.
  final String errorMessage;
  final VoidCallback? onOpenMeals;

  double _ratio(int value, int target) {
    if (target <= 0) return 0;
    return (value / target).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    // Glosario: nunca «Restan 0» ni negativos; sin meta no hay nada que restar.
    final remaining = data.targetKcal > 0
        ? AppFormat.remaining(data.consumedKcal, data.targetKcal, unit: 'kcal')
        : null;
    final kcalRatio = _ratio(data.consumedKcal, data.targetKcal);

    return DashboardBlockShell(
      title: 'Nutrición de hoy',
      icon: Icons.restaurant_outlined,
      status: status,
      loadingMessage: 'Cargando nutrición…',
      emptyTitle: 'Sin comidas hoy',
      emptyMessage: 'Aún no registras comidas hoy. Agrega tu primera comida para ver tus macros.',
      errorMessage: errorMessage,
      onRetry: onRetry,
      emptyActionLabel: 'Registrar comida',
      onEmptyAction: onOpenMeals,
      trailing: onOpenMeals == null
          ? null
          : SecondaryButton(
              label: 'Ver diario',
              size: SecondaryButtonSize.compact,
              onPressed: onOpenMeals,
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                AppFormat.number(data.consumedKcal, maxDecimals: 0),
                style: AppTypography.metricValue,
              ),
              const SizedBox(width: AppSpacing.xxs),
              Flexible(
                child: Text(
                  '/ ${AppFormat.kcal(data.targetKcal)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.label,
                ),
              ),
              const SizedBox(width: AppSpacing.xxs),
              Expanded(
                child: Text(
                  remaining ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: AppTypography.meta,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          _GlassProgressBar(progress: kcalRatio, height: 8),
          const SizedBox(height: AppSpacing.base),
          Row(
            children: [
              Expanded(
                child: _MacroMetricTile(
                  label: 'Proteína',
                  value: AppFormat.progress(
                    data.proteinGrams,
                    data.proteinTargetGrams,
                    unit: 'g',
                  ),
                  progress: _ratio(data.proteinGrams, data.proteinTargetGrams),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: _MacroMetricTile(
                  label: 'Carbohidratos',
                  value: AppFormat.progress(
                    data.carbsGrams,
                    data.carbsTargetGrams,
                    unit: 'g',
                  ),
                  progress: _ratio(data.carbsGrams, data.carbsTargetGrams),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: _MacroMetricTile(
                  label: 'Grasa',
                  value: AppFormat.progress(
                    data.fatGrams,
                    data.fatTargetGrams,
                    unit: 'g',
                  ),
                  progress: _ratio(data.fatGrams, data.fatTargetGrams),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MacroMetricTile extends StatelessWidget {
  const _MacroMetricTile({
    required this.label,
    required this.value,
    required this.progress,
  });

  final String label;
  final String value;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.option),
        color: AppColors.glassTileFill,
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Términos del glosario (Proteína, Carbohidratos, Grasa). En un
          // tercio de la tarjeta «Carbohidratos» puede no caber: se reduce en
          // vez de partirse en dos renglones.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            // `textSecondary` y no `textMuted`: dentro del tile `textMuted`
            // queda por debajo de 4.5:1 (#226).
            child: Text(
              label,
              maxLines: 1,
              style: AppTypography.micro.copyWith(
                color: AppColors.textSecondary,
                letterSpacing: 0,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.meta.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          _GlassProgressBar(progress: progress, height: 5),
        ],
      ),
    );
  }
}

class _GlassProgressBar extends StatelessWidget {
  const _GlassProgressBar({required this.progress, required this.height});

  final double progress;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.pill),
      child: Container(
        height: height,
        color: AppColors.controlTrack,
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: progress.clamp(0.0, 1.0),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.pill),
              gradient: const LinearGradient(
                colors: [AppColors.accentWhite, AppColors.accentSilver],
              ),
            ),
            child: SizedBox(height: height),
          ),
        ),
      ),
    );
  }
}
