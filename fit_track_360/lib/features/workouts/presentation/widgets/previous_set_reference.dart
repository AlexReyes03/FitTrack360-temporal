import 'package:flutter/material.dart';

import '../../../../core/units/measurement_units.dart';
import '../../../../core/units/units_preference.dart';
import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_radii.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/tokens/app_typography.dart';
import '../../domain/exercise_reference.dart';

/// Referencia de la serie anterior, o el aviso cuando no hay historial.
class PreviousSetReferenceView extends StatelessWidget {
  const PreviousSetReferenceView({
    super.key,
    required this.reference,
    this.emptyLabel = 'Sin registro anterior',
    this.units,
  });

  final PreviousSetReference? reference;
  final String emptyLabel;

  /// Unidades en que se muestra el peso (guardado en kg); por defecto la
  /// preferencia de la app (UX-14).
  final MeasurementUnits? units;

  @override
  Widget build(BuildContext context) {
    final reference = this.reference;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.hairline,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.badge),
        color: AppColors.glassRimFaint,
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Text(
        reference == null ? emptyLabel : 'Anterior: ${_format(reference)}',
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        // `textSecondary` también sin referencia: `textMuted` no llega a
        // 4.5:1 dentro de la tarjeta (UX-06, #226).
        style: AppTypography.meta.copyWith(color: AppColors.textSecondary),
      ),
    );
  }

  String _format(PreviousSetReference reference) {
    final weight = reference.weightKg;
    if (weight == null) return '${reference.reps} reps';
    final units = this.units ?? appUnitsPreference.value;
    return '${units.formatWeight(weight, trimZero: true)} × ${reference.reps}';
  }
}
