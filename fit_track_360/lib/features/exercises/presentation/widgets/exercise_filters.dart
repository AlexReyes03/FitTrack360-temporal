import 'package:flutter/material.dart';

import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_radii.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/tokens/app_typography.dart';
import '../../data/exercise_labels.dart';

/// Filtros por zona del cuerpo, equipo y músculo objetivo. Los nombres vienen
/// de [ExerciseFieldLabels] para coincidir con el detalle.
class ExerciseFilters extends StatelessWidget {
  const ExerciseFilters({
    super.key,
    required this.bodyPart,
    required this.equipment,
    required this.target,
    required this.onBodyPartChanged,
    required this.onEquipmentChanged,
    required this.onTargetChanged,
  });

  /// Valor de "sin filtro"; `DropdownButton` no acepta `null` como selección.
  static const String anyValue = '';

  final String? bodyPart;
  final String? equipment;
  final String? target;
  final ValueChanged<String?> onBodyPartChanged;
  final ValueChanged<String?> onEquipmentChanged;
  final ValueChanged<String?> onTargetChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        _FilterDropdown(
          label: ExerciseFieldLabels.bodyPart,
          value: bodyPart,
          optionLabel: translateBodyPart,
          options: bodyPartOptions,
          onChanged: onBodyPartChanged,
        ),
        _FilterDropdown(
          label: ExerciseFieldLabels.equipment,
          value: equipment,
          optionLabel: translateEquipment,
          options: equipmentOptions,
          onChanged: onEquipmentChanged,
        ),
        _FilterDropdown(
          label: ExerciseFieldLabels.target,
          value: target,
          optionLabel: translateTarget,
          options: targetOptions,
          onChanged: onTargetChanged,
        ),
      ],
    );
  }
}

class _FilterDropdown extends StatelessWidget {
  const _FilterDropdown({
    required this.label,
    required this.value,
    required this.options,
    required this.optionLabel,
    required this.onChanged,
  });

  final String label;
  final String? value;
  final List<String> options;
  final String Function(String) optionLabel;
  final ValueChanged<String?> onChanged;

  /// Ancho de cada filtro: caben dos por fila a 360 dp.
  static const double _width = 168;

  @override
  Widget build(BuildContext context) {
    // Un nodo por filtro («Zona del cuerpo, Todos»): sin la etiqueta, los
    // tres se leían solo como «Todos» (QA-11).
    return MergeSemantics(
      child: SizedBox(
        width: _width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: AppTypography.meta),
            const SizedBox(height: AppSpacing.xxs),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              decoration: BoxDecoration(
                color: AppColors.inputFill,
                borderRadius: BorderRadius.circular(AppRadii.input),
                border: Border.all(color: AppColors.glassBorder),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: value ?? ExerciseFilters.anyValue,
                  isExpanded: true,
                  dropdownColor: AppColors.bgMid,
                  borderRadius: BorderRadius.circular(AppRadii.input),
                  style: AppTypography.label.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w400,
                  ),
                  iconEnabledColor: AppColors.textMuted,
                  items: [
                    const DropdownMenuItem<String>(
                      value: ExerciseFilters.anyValue,
                      child: Text('Todos'),
                    ),
                    for (final option in options)
                      DropdownMenuItem<String>(
                        value: option,
                        child: Text(
                          optionLabel(option),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (selected) => onChanged(
                    selected == null || selected == ExerciseFilters.anyValue
                        ? null
                        : selected,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
