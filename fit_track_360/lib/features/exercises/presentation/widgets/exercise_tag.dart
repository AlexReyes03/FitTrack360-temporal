import 'package:flutter/material.dart';

import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_radii.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/tokens/app_typography.dart';

/// Etiqueta compacta del catálogo.
class ExerciseTag extends StatelessWidget {
  const ExerciseTag(this.label, {super.key, this.highlight = false});

  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.hairline,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.badge),
        color: highlight ? AppColors.glassFillStrong : AppColors.glassTileFill,
        border: Border.all(
          color: highlight
              ? AppColors.glassBorderStrong
              : AppColors.glassBorder,
        ),
      ),
      child: Text(
        label,
        style: AppTypography.micro.copyWith(
          color: highlight ? AppColors.textPrimary : AppColors.textSecondary,
          letterSpacing: 0,
        ),
      ),
    );
  }
}
