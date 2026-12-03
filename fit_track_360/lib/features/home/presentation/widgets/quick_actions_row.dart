import 'package:flutter/material.dart';

import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_radii.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/tokens/app_typography.dart';

/// Modelo visual para una tarjeta de acceso rapido en Home.
class QuickActionItem {
  const QuickActionItem({
    required this.label,
    required this.icon,
    this.subtitle,
    this.onTap,
  });

  final String label;
  final String? subtitle;
  final IconData icon;
  final VoidCallback? onTap;
}

/// Bloque de accesos rapidos con cards glass monocromas y estado tactil
/// Pressed segun el design system.
class QuickActionsRow extends StatelessWidget {
  const QuickActionsRow({
    super.key,
    required this.actions,
    this.title = 'ACCESOS RÁPIDOS',
  });

  final String? title;
  final List<QuickActionItem> actions;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (title != null && title!.isNotEmpty) ...[
          Text(
            title!,
            style: AppTypography.meta.copyWith(
              color: AppColors.zinc200,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        LayoutBuilder(
          builder: (context, constraints) {
            const spacing = AppSpacing.xs;
            final textScaler = MediaQuery.textScalerOf(context);
            final columnWidth = (constraints.maxWidth - spacing) / 2;
            final twoColumns =
                constraints.maxWidth >= 280 &&
                _wordsFit(actions, columnWidth - _cardChrome, textScaler);
            if (!twoColumns) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, action) in actions.indexed) ...[
                    if (index > 0) const SizedBox(height: spacing),
                    _QuickActionCard(action: action),
                  ],
                ],
              );
            }
            // Filas de dos tarjetas con la misma altura: si una ocupa dos
            // renglones, su pareja crece igual (#285).
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < actions.length; i += 2) ...[
                  if (i > 0) const SizedBox(height: spacing),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: _QuickActionCard(action: actions[i])),
                        const SizedBox(width: spacing),
                        Expanded(
                          child: i + 1 < actions.length
                              ? _QuickActionCard(action: actions[i + 1])
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Padding horizontal de la tarjeta.
const double _cardPaddingX = AppSpacing.sm;

/// Lado del ícono de la tarjeta.
const double _iconBox = 32;

/// Ancho que ocupa la tarjeta fuera del texto: padding (12 + 12), icono (32)
/// y separación (8).
const double _cardChrome = _cardPaddingX * 2 + _iconBox + AppSpacing.xs;

final TextStyle _labelStyle = AppTypography.body.copyWith(
  color: AppColors.textPrimary,
  fontWeight: FontWeight.w600,
);

final TextStyle _subtitleStyle = AppTypography.micro.copyWith(
  color: AppColors.textSecondary,
);

/// Cada palabra de los textos cabe completa en [maxWidth]. Si alguna no cabe
/// (pantalla chica o texto grande), las tarjetas pasan a una columna para
/// no cortar palabras ni recortarlas con «…» (#285).
bool _wordsFit(
  List<QuickActionItem> actions,
  double maxWidth,
  TextScaler textScaler,
) {
  for (final action in actions) {
    final texts = [
      (action.label, _labelStyle),
      if (action.subtitle != null) (action.subtitle!, _subtitleStyle),
    ];
    for (final (text, style) in texts) {
      for (final word in text.split(' ')) {
        final painter = TextPainter(
          text: TextSpan(text: word, style: style),
          textDirection: TextDirection.ltr,
          textScaler: textScaler,
          maxLines: 1,
        )..layout();
        final width = painter.width;
        painter.dispose();
        if (width > maxWidth) return false;
      }
    }
  }
  return true;
}

class _QuickActionCard extends StatefulWidget {
  const _QuickActionCard({required this.action});

  final QuickActionItem action;

  @override
  State<_QuickActionCard> createState() => _QuickActionCardState();
}

class _QuickActionCardState extends State<_QuickActionCard> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.action.onTap != null;
    final subtitle = widget.action.subtitle;
    final hasSubtitle = subtitle != null && subtitle.isNotEmpty;

    // Una sola etiqueta (título + subtítulo): sin excluir la semántica de los
    // `Text` hijos, VoiceOver repetía el título (#256).
    return Semantics(
      button: true,
      enabled: enabled,
      label: hasSubtitle
          ? '${widget.action.label}\n$subtitle'
          : widget.action.label,
      onTap: widget.action.onTap,
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? (_) => _setPressed(true) : null,
          onTapUp: enabled ? (_) => _setPressed(false) : null,
          onTapCancel: () => _setPressed(false),
          onTap: widget.action.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
            constraints: const BoxConstraints(minHeight: _minTapTarget),
            padding: const EdgeInsets.symmetric(
              horizontal: _cardPaddingX,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.option),
              color: _pressed
                  ? AppColors.glassFillPressedSoft
                  : AppColors.glassTileFill,
              border: Border.all(
                color: _pressed ? AppColors.glassRim : AppColors.glassBorder,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: _iconBox,
                  height: _iconBox,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadii.badge),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        AppColors.glassFillSelected,
                        AppColors.glassTileFill,
                      ],
                    ),
                    border: Border.all(color: AppColors.glassBorder),
                  ),
                  child: Icon(
                    widget.action.icon,
                    size: 18,
                    color: AppColors.accentWhite,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Sin recorte: el título y el subtítulo pasan a otro
                      // renglón en vez de terminar en «…» (#285).
                      Text(widget.action.label, style: _labelStyle),
                      if (widget.action.subtitle != null &&
                          widget.action.subtitle!.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.hairline),
                        Text(widget.action.subtitle!, style: _subtitleStyle),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Área táctil mínima (Material y Apple HIG).
const double _minTapTarget = 48;
