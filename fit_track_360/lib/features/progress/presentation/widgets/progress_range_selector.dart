import 'package:flutter/material.dart';

import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_radii.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/tokens/app_typography.dart';
import '../state/progress_view_state.dart';

/// Selector segmentado Liquid Glass para elegir rango temporal (7 días a 1 año).
///
/// Cada opción mide al menos [minTapHeight] (48 dp, UX-06 #226) y se anuncia
/// como botón con su estado «seleccionado».
class ProgressRangeSelector extends StatelessWidget {
  const ProgressRangeSelector({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  /// Alto mínimo del área táctil de cada opción.
  static const double minTapHeight = 48;

  final ProgressRange selected;
  final ValueChanged<ProgressRange> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xxs),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.pill),
        color: AppColors.controlFillIdle,
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Row(
        children: ProgressRange.values.map((range) {
          final isSelected = range == selected;
          return Expanded(
            child: Semantics(
              button: true,
              // Opciones excluyentes: el lector anuncia cuál está elegida
              // (iOS: rasgo «seleccionado»; H-19b de QA7).
              selected: isSelected,
              inMutuallyExclusiveGroup: true,
              label: range.description,
              excludeSemantics: true,
              onTap: () => onSelected(range),
              child: GestureDetector(
                key: Key('progress-range-${range.name}'),
                onTap: () => onSelected(range),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  constraints: const BoxConstraints(minHeight: minTapHeight),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                    color: isSelected
                        ? AppColors.accentWhite
                        : Colors.transparent,
                    boxShadow: isSelected
                        ? const [
                            BoxShadow(
                              color: AppColors.glassFillSelected,
                              blurRadius: 12,
                              offset: Offset(0, 4),
                            ),
                          ]
                        : null,
                  ),
                  // Con texto grande en pantallas chicas la etiqueta se reduce
                  // en vez de cortarse («30 dí…»).
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xxs,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      range.label,
                      maxLines: 1,
                      softWrap: false,
                      style: AppTypography.label.copyWith(
                        fontWeight: isSelected
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: isSelected
                            ? AppColors.textOnAccent
                            : AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
