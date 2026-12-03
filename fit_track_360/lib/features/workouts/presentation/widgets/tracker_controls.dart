import 'package:flutter/material.dart';

import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_radii.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/tokens/app_typography.dart';

/// Área táctil mínima (48 × 48 pt) de los controles del feature, aunque el
/// dibujo glass sea más pequeño.
const double trackerMinTapTarget = kMinInteractiveDimension;

/// Control táctil cuadrado para acciones rápidas de solo icono (+/−, marcar
/// serie, eliminar, cerrar).
///
/// Los botones con texto usan `SecondaryButton` y el «Volver» de cabecera,
/// `PageHeader`; el DS aún no tiene un botón de solo icono con variantes
/// seleccionada y destructiva, por eso este control sigue en el feature, con
/// tokens del DS y área táctil de 48 dp.
class TrackerIconControl extends StatefulWidget {
  const TrackerIconControl({
    super.key,
    required this.icon,
    required this.tooltip,
    this.selected = false,
    this.destructive = false,
    this.size = 36,
    this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final bool selected;
  final bool destructive;
  final double size;
  final VoidCallback? onPressed;

  @override
  State<TrackerIconControl> createState() => _TrackerIconControlState();
}

class _TrackerIconControlState extends State<TrackerIconControl> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final foregroundColor = widget.destructive
        ? AppColors.dangerText
        : widget.selected
        ? AppColors.textOnAccent
        : AppColors.textPrimary;

    final backgroundColor = widget.destructive
        ? AppColors.dangerFill
        : widget.selected
        ? AppColors.accentWhite
        : _pressed
        ? AppColors.glassFillSelected
        : AppColors.skeletonFill;

    final borderColor = widget.destructive
        ? AppColors.dangerBorder
        : widget.selected
        ? AppColors.ctaBorder
        : _pressed
        ? AppColors.glassBorderStrong
        : AppColors.glassBorder;

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.tooltip,
      child: Tooltip(
        message: widget.tooltip,
        // La etiqueta ya está en `Semantics`; sin esto iOS lee «Volver |
        // Volver» (QA-11).
        excludeFromSemantics: true,
        child: Opacity(
          opacity: enabled ? 1 : 0.45,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
            onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
            onTapCancel: enabled
                ? () => setState(() => _pressed = false)
                : null,
            onTap: widget.onPressed,
            // El dibujo puede medir menos, pero el área táctil no baja de 48.
            child: SizedBox.square(
              dimension: widget.size < trackerMinTapTarget
                  ? trackerMinTapTarget
                  : widget.size,
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  curve: Curves.easeOut,
                  transform: Matrix4.translationValues(0, _pressed ? 1 : 0, 0),
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadii.badge + 2),
                    color: backgroundColor,
                    border: Border.all(color: borderColor),
                  ),
                  child: Icon(widget.icon, size: 18, color: foregroundColor),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Etiqueta/chip de estado o tag muscular estilo Liquid Glass.
class TrackerTagChip extends StatelessWidget {
  const TrackerTagChip({
    super.key,
    required this.label,
    this.highlighted = false,
  });

  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.pill),
        color: highlighted
            ? AppColors.glassFillSelected
            : AppColors.glassRimFaint,
        border: Border.all(
          color: highlighted
              ? AppColors.glassBorderStrong
              : AppColors.glassBorder,
        ),
      ),
      child: Text(
        label,
        style: AppTypography.meta.copyWith(
          height: 1.2,
          color: highlighted ? AppColors.textPrimary : AppColors.textSecondary,
        ),
      ),
    );
  }
}
