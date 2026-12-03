import 'package:flutter/material.dart';

import '../tokens/app_colors.dart';
import '../tokens/app_radii.dart';
import '../tokens/app_spacing.dart';
import '../tokens/app_typography.dart';

/// Cabecera de pantalla secundaria (organismo del DS).
///
/// Anatomía: botón «Volver» glass de 48 dp → título `AppTypography.pageTitle`
/// (con subtítulo opcional en `textSecondary`) → acción [trailing] opcional.
///
/// El botón «Volver» resuelve la navegación así:
/// 1. Si hay [onBack], lo llama (la pantalla decide).
/// 2. Si no, y la ruta actual puede cerrarse, hace `Navigator.maybePop`.
/// 3. Si no hay a dónde regresar, llama a [onBackFallback] (p. ej.
///    `context.go('/app')`), para que el botón nunca quede sin efecto.
///
/// Con [singleLineTitle] el título va en una sola línea y se reduce si no
/// cabe (p. ej. «Entrenamientos» o «Entrenamiento en curso» en 360 dp o con
/// texto grande), en lugar de partir una palabra larga en dos renglones.
/// Con [wrapTitle] el título no se corta: ocupa los renglones que necesite
/// (nombres largos escritos por la persona).
///
/// El botón «Volver» y [trailing] se alinean arriba con el título (QA-12,
/// H-16): con un encabezado alto (título de dos líneas y subtítulo largo) no
/// quedan a media altura. Con un encabezado de una línea el texto se centra
/// en la altura del botón (48 dp), como antes.
///
/// Se coloca en el slot `header` de `AppScaffoldTemplate` o de
/// `FormPageTemplate`.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.showBack = true,
    this.onBack,
    this.onBackFallback,
    this.backTooltip = 'Volver',
    this.singleLineTitle = false,
    this.wrapTitle = false,
  }) : assert(
         !(singleLineTitle && wrapTitle),
         'singleLineTitle y wrapTitle son excluyentes',
       );

  final String title;
  final String? subtitle;

  /// Acción opcional a la derecha (p. ej. un `SecondaryButton` compacto).
  final Widget? trailing;

  /// `false` en pantallas raíz (pestañas) que no tienen a dónde regresar.
  final bool showBack;

  /// Reemplaza el comportamiento por defecto del botón «Volver».
  final VoidCallback? onBack;

  /// Destino cuando no hay ruta previa que cerrar (deep link, `go`).
  final VoidCallback? onBackFallback;

  final String backTooltip;

  /// `true`: título en una línea que se reduce (`FittedBox.scaleDown`) si no
  /// cabe; `false` (por defecto): hasta dos líneas con elipsis.
  final bool singleLineTitle;

  /// `true`: el título ocupa las líneas que necesite, sin «…». Para textos
  /// que escribe la persona y que no se repiten en la pantalla, como el
  /// nombre de una rutina (hasta 120 caracteres; QA-16, N-05). Reducirlo a
  /// una línea lo haría ilegible.
  final bool wrapTitle;

  void _handleBack(BuildContext context) {
    if (onBack != null) {
      onBack!();
      return;
    }
    final navigator = Navigator.maybeOf(context);
    if (navigator != null && navigator.canPop()) {
      navigator.maybePop();
      return;
    }
    onBackFallback?.call();
  }

  @override
  Widget build(BuildContext context) {
    // Sin botón ni acción (pestaña raíz) no hay nada que alinear: el alto es
    // el del texto.
    final minHeight = showBack || trailing != null ? GlassBackButton.size : 0.0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showBack) ...[
          GlassBackButton(
            tooltip: backTooltip,
            onPressed: () => _handleBack(context),
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
        Expanded(
          // Al menos la altura del botón, centrado: los encabezados de una
          // línea se ven igual que con la fila centrada.
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: singleLineTitle
                      ? FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            title,
                            maxLines: 1,
                            softWrap: false,
                            style: AppTypography.pageTitle,
                          ),
                        )
                      : Text(
                          title,
                          maxLines: wrapTitle ? null : 2,
                          overflow: wrapTitle ? null : TextOverflow.ellipsis,
                          style: AppTypography.pageTitle,
                        ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.hairline),
                  Text(
                    subtitle!,
                    style: AppTypography.body.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AppSpacing.sm),
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Center(widthFactor: 1, heightFactor: 1, child: trailing),
          ),
        ],
      ],
    );
  }
}

/// Botón cuadrado glass de 48 dp con flecha de regreso y tooltip.
///
/// Es el control «Volver» de [PageHeader]; se expone para cabeceras que aún
/// no pueden usar el organismo completo (p. ej. barras de sesión activa).
class GlassBackButton extends StatefulWidget {
  const GlassBackButton({
    super.key,
    required this.onPressed,
    this.tooltip = 'Volver',
    this.icon = Icons.arrow_back_rounded,
  });

  /// Lado del área táctil y del vidrio (mínimo accesible de 48 dp).
  static const double size = 48;

  final VoidCallback? onPressed;
  final String tooltip;
  final IconData icon;

  @override
  State<GlassBackButton> createState() => _GlassBackButtonState();
}

class _GlassBackButtonState extends State<GlassBackButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: widget.tooltip,
      onTap: widget.onPressed,
      excludeSemantics: true,
      child: Tooltip(
        message: widget.tooltip,
        excludeFromSemantics: true,
        child: Opacity(
          opacity: enabled ? 1 : 0.55,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: enabled ? (_) => _setPressed(true) : null,
            onTapUp: enabled ? (_) => _setPressed(false) : null,
            onTapCancel: () => _setPressed(false),
            onTap: widget.onPressed,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              curve: Curves.easeOut,
              width: GlassBackButton.size,
              height: GlassBackButton.size,
              transform: Matrix4.translationValues(0, _pressed ? -1 : 0, 0),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.option),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: _pressed
                      ? const [
                          AppColors.glassFillPressedStrong,
                          AppColors.glassFillPressedSoft,
                        ]
                      : const [
                          AppColors.glassFillStrong,
                          AppColors.glassFillSoft,
                        ],
                ),
                border: Border.all(
                  color: _pressed
                      ? AppColors.glassBorderPressed
                      : AppColors.glassBorderStrong,
                ),
              ),
              child: Icon(widget.icon, size: 22, color: AppColors.textPrimary),
            ),
          ),
        ),
      ),
    );
  }
}
