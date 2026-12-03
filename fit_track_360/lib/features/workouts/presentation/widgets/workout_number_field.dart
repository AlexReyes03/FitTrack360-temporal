import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_radii.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/tokens/app_typography.dart';
import 'tracker_controls.dart';

/// Filtros de captura numérica del feature de entrenamientos.
///
/// Los campos de abajo siguen en el feature porque `DsTextField` no tiene
/// stepper −/+, texto de ayuda ni sufijo; usan solo tokens del DS.
abstract final class WorkoutInputFormatters {
  /// Solo dígitos (repeticiones, descanso, duración).
  static final List<TextInputFormatter> integer = [
    FilteringTextInputFormatter.digitsOnly,
    LengthLimitingTextInputFormatter(4),
  ];

  /// Dígitos con un separador decimal (`.` o `,`) y hasta dos decimales.
  static final List<TextInputFormatter> decimal = [
    FilteringTextInputFormatter.allow(RegExp(r'^\d{0,4}([.,]\d{0,2})?')),
  ];
}

/// Campo numérico con stepper −/+ del tracker y del editor de series.
///
/// Muestra [errorText] bajo el campo y pinta el borde en rojo; así cada campo
/// indica su propio error en lugar de un mensaje global. Al enfocarlo se
/// selecciona todo el texto: escribir reemplaza el valor precargado (p. ej.
/// el «0» del peso) en vez de añadirse a él («0100»).
class WorkoutStepperField extends StatefulWidget {
  const WorkoutStepperField({
    super.key,
    required this.label,
    required this.controller,
    required this.decrementTooltip,
    required this.incrementTooltip,
    required this.inputFormatters,
    this.keyboardType = TextInputType.number,
    this.textInputAction = TextInputAction.done,
    this.onSubmitted,
    this.hasError = false,
    this.errorText,
    this.fieldKey,
    this.onChanged,
    this.onDecrement,
    this.onIncrement,
  });

  final String label;
  final TextEditingController controller;
  final String decrementTooltip;
  final String incrementTooltip;
  final List<TextInputFormatter> inputFormatters;
  final TextInputType keyboardType;

  /// Acción del teclado: `next` avanza al siguiente campo y `done` lo cierra.
  final TextInputAction textInputAction;
  final ValueChanged<String>? onSubmitted;
  final bool hasError;
  final String? errorText;

  /// Llave del `TextField` interno, útil para pruebas.
  final Key? fieldKey;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onDecrement;
  final VoidCallback? onIncrement;

  @override
  State<WorkoutStepperField> createState() => _WorkoutStepperFieldState();
}

class _WorkoutStepperFieldState extends State<WorkoutStepperField> {
  final _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_selectAllOnFocus);
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_selectAllOnFocus)
      ..dispose();
    super.dispose();
  }

  /// Tras el toque que enfoca el campo (que coloca el cursor), selecciona
  /// todo el texto en el siguiente cuadro.
  void _selectAllOnFocus() {
    if (!_focusNode.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_focusNode.hasFocus) return;
      final controller = widget.controller;
      controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: controller.text.length,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final showError = widget.hasError || widget.errorText != null;
    final borderColor = showError
        ? AppColors.dangerBorder
        : AppColors.inputBorder;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Text(
            widget.label,
            style: AppTypography.meta.copyWith(
              color: showError ? AppColors.dangerText : AppColors.textSecondary,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Row(
          children: [
            TrackerIconControl(
              icon: Icons.remove_rounded,
              tooltip: widget.decrementTooltip,
              onPressed: widget.onDecrement,
            ),
            const SizedBox(width: AppSpacing.xxs),
            Expanded(
              child: Semantics(
                label: widget.label,
                child: TextField(
                  key: widget.fieldKey,
                  controller: widget.controller,
                  focusNode: _focusNode,
                  keyboardType: widget.keyboardType,
                  textInputAction: widget.textInputAction,
                  onSubmitted: widget.onSubmitted,
                  inputFormatters: widget.inputFormatters,
                  textAlign: TextAlign.center,
                  onChanged: widget.onChanged,
                  style: AppTypography.cardTitle.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                  cursorColor: AppColors.accentWhite,
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: AppColors.inputFill,
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.xs,
                      horizontal: AppSpacing.xs,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadii.badge + 2),
                      borderSide: BorderSide(color: borderColor),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadii.badge + 2),
                      borderSide: BorderSide(
                        color: showError
                            ? AppColors.dangerBorder
                            : AppColors.inputBorderFocused,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xxs),
            TrackerIconControl(
              icon: Icons.add_rounded,
              tooltip: widget.incrementTooltip,
              onPressed: widget.onIncrement,
            ),
          ],
        ),
        if (widget.errorText != null) ...[
          const SizedBox(height: AppSpacing.xxs),
          Text(
            widget.errorText!,
            style: AppTypography.meta.copyWith(
              height: 1.3,
              color: AppColors.dangerText,
            ),
          ),
        ],
      ],
    );
  }
}

/// Campo numérico glass con etiqueta, ayuda, sufijo y error propio (mismo
/// estilo que `DsTextField`).
class WorkoutNumberField extends StatelessWidget {
  const WorkoutNumberField({
    super.key,
    required this.label,
    required this.controller,
    required this.inputFormatters,
    this.keyboardType = TextInputType.number,
    this.textInputAction = TextInputAction.next,
    this.onSubmitted,
    this.focusNode,
    this.helperText,
    this.errorText,
    this.suffixText,
    this.enabled = true,
    this.fieldKey,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final List<TextInputFormatter> inputFormatters;
  final TextInputType keyboardType;

  /// Acción del teclado; por defecto «Siguiente» (formularios de varios
  /// campos).
  final TextInputAction textInputAction;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final String? helperText;
  final String? errorText;
  final String? suffixText;
  final bool enabled;
  final Key? fieldKey;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // La etiqueta visible se anuncia en el propio campo.
        ExcludeSemantics(child: Text(label, style: AppTypography.label)),
        const SizedBox(height: AppSpacing.xs),
        Semantics(
          label: label,
          child: TextField(
            key: fieldKey,
            controller: controller,
            focusNode: focusNode,
            keyboardType: keyboardType,
            textInputAction: textInputAction,
            onSubmitted: onSubmitted,
            inputFormatters: inputFormatters,
            enabled: enabled,
            onChanged: onChanged,
            style: AppTypography.body,
            cursorColor: AppColors.accentWhite,
            decoration: InputDecoration(
              helperText: errorText == null ? helperText : null,
              helperMaxLines: 2,
              // `caption` ya va en `textSecondary`: `textMuted` no llega a
              // 4.5:1 sobre la tarjeta (UX-06, #226).
              helperStyle: AppTypography.caption,
              errorText: errorText,
              errorMaxLines: 2,
              errorStyle: AppTypography.caption.copyWith(
                color: AppColors.dangerText,
              ),
              suffixText: suffixText,
              suffixStyle: AppTypography.body.copyWith(
                color: AppColors.textSecondary,
              ),
              filled: true,
              fillColor: AppColors.inputFill,
              contentPadding: const EdgeInsets.symmetric(
                vertical: AppSpacing.sm,
                horizontal: AppSpacing.base,
              ),
              enabledBorder: _border(AppColors.inputBorder),
              focusedBorder: _border(AppColors.inputBorderFocused, width: 1.5),
              disabledBorder: _border(AppColors.inputBorderDisabled),
              errorBorder: _border(AppColors.dangerBorder),
              focusedErrorBorder: _border(AppColors.dangerBorder, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }

  static OutlineInputBorder _border(Color color, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.input),
        borderSide: BorderSide(color: color, width: width),
      );
}
