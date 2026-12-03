import 'package:flutter/material.dart';

import '../../../../design_system/components/page_header.dart';
import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/tokens/app_typography.dart';

/// Cabecera de Entrenamientos con la anatomía de `PageHeader` («Volver» glass
/// de 48 dp → título `pageTitle` con subtítulo opcional), pero con el título
/// en una sola línea que se reduce si no cabe.
///
/// `PageHeader` parte el título en hasta dos líneas; con «Entrenamientos» o
/// «Entrenamiento en curso» (una sola palabra larga) en 360 dp o con texto
/// grande eso cortaba la palabra a la mitad. Usa [GlassBackButton], que el DS
/// expone para estas cabeceras.
class WorkoutPageHeader extends StatelessWidget {
  const WorkoutPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.showBack = true,
    this.onBack,
  });

  final String title;
  final String? subtitle;

  /// `false` en la pestaña raíz, que no tiene a dónde regresar.
  final bool showBack;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final subtitle = this.subtitle;
    return Row(
      children: [
        if (showBack) ...[
          GlassBackButton(onPressed: onBack),
          const SizedBox(width: AppSpacing.sm),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    title,
                    maxLines: 1,
                    softWrap: false,
                    style: AppTypography.pageTitle,
                  ),
                ),
              ),
              if (subtitle != null && subtitle.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.hairline),
                Text(
                  subtitle,
                  style: AppTypography.body.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
