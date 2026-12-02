import 'package:flutter/material.dart';

import '../../../../design_system/components/glass_surface.dart';
import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_radii.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/tokens/app_typography.dart';
import '../../data/routines_reader.dart';
import '../../../exercises/presentation/exercise_display_name.dart';

/// Ejercicio del detalle con su ordinal visible y objetivos opcionales.
class RoutineExerciseTile extends StatelessWidget {
  const RoutineExerciseTile({
    super.key,
    required this.ordinal,
    required this.exercise,
  });

  /// Diámetro de la insignia del ordinal.
  static const double _badgeSize = 28;

  final int ordinal;
  final RoutineExerciseSummary exercise;

  @override
  Widget build(BuildContext context) {
    final target = exercise.targetLabel;

    return GlassSurface(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.base,
        vertical: AppSpacing.sm,
      ),
      radius: AppRadii.inner,
      child: Row(
        children: [
          Container(
            width: _badgeSize,
            height: _badgeSize,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.glassRimFaint,
              border: Border.all(color: AppColors.glassBorder),
            ),
            // `textSecondary`: el ordinal es informativo y debe dar ≥ 4.5:1.
            child: Text('$ordinal', style: AppTypography.meta),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  exerciseDisplayName(exercise.displayName),
                  style: AppTypography.cardTitle,
                ),
                if (target != null) ...[
                  const SizedBox(height: AppSpacing.hairline),
                  Text(target, style: AppTypography.caption),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
