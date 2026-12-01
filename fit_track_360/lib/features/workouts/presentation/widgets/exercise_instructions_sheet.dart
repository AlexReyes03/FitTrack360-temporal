import 'package:flutter/material.dart';

import '../../../../design_system/components/glass_bottom_sheet.dart';
import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/tokens/app_typography.dart';

/// Texto cuando el catálogo no trae instrucciones del ejercicio.
const String noExerciseInstructionsMessage =
    'Este ejercicio aún no tiene instrucciones en el catálogo.';

/// Hoja «Ver instrucciones» del tracker (QA-03): título «Instrucciones» y el
/// fondo opaco de [showGlassBottomSheet], así no se lee el contenido de atrás.
/// Un texto largo se desplaza dentro de la hoja.
Future<void> showExerciseInstructionsSheet(
  BuildContext context, {
  required String? instructions,
}) {
  final text = instructions?.trim();
  return showGlassBottomSheet<void>(
    context: context,
    title: 'Instrucciones',
    isScrollControlled: true,
    builder: (_) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sm,
        0,
        AppSpacing.sm,
        AppSpacing.sm,
      ),
      child: Text(
        (text == null || text.isEmpty) ? noExerciseInstructionsMessage : text,
        style: AppTypography.body.copyWith(color: AppColors.textPrimary),
      ),
    ),
  );
}
