import 'package:flutter/material.dart';

import '../../core/format/app_format.dart';
import '../tokens/app_typography.dart';

/// Contador de caracteres de los campos con `maxLength` (QA-16, resto de
/// H-07): «0/1,000» con separador de miles, como el resto de la app
/// (glosario §3). El contador por defecto de Flutter escribe «0/1000».
///
/// El lector de pantalla oye lo que queda («Quedan 1,000 caracteres»), igual
/// que con el contador de Flutter; `TextField` ya lo envuelve en un
/// `Semantics(liveRegion:)` mientras el campo tiene el foco.
Widget? appCharacterCounter(
  BuildContext context, {
  required int currentLength,
  required bool isFocused,
  required int? maxLength,
}) {
  if (maxLength == null || maxLength <= 0) return null;
  final remaining = (maxLength - currentLength).clamp(0, maxLength);
  return Text(
    '${AppFormat.number(currentLength)}/${AppFormat.number(maxLength)}',
    style: AppTypography.meta,
    semanticsLabel: MaterialLocalizations.of(context)
        .remainingTextFieldCharacterCount(remaining),
  );
}
