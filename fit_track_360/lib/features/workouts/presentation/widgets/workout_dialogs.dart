import 'package:flutter/material.dart';

import '../../../../design_system/components/glass_dialog.dart';

/// Confirmación glass del feature de entrenamientos (acción destructiva por
/// defecto).
///
/// Devuelve `true` solo si la persona confirma. Usa [showGlassConfirmDialog]
/// del DS: `GlassDialog` con la acción principal arriba y [cancelLabel] como
/// `SecondaryButton`.
Future<bool> showWorkoutConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Cancelar',
  bool destructive = true,
}) => showGlassConfirmDialog(
  context: context,
  title: title,
  message: message,
  confirmLabel: confirmLabel,
  cancelLabel: cancelLabel,
  destructive: destructive,
);

/// «¿Descartar cambios?» al salir de un formulario modificado.
Future<bool> showDiscardChangesDialog(BuildContext context) =>
    showWorkoutConfirmDialog(
      context,
      title: '¿Descartar cambios?',
      message: 'Si sales ahora, perderás lo que capturaste.',
      confirmLabel: 'Descartar',
      cancelLabel: 'Seguir editando',
    );

/// Confirmación al salir del tracker con una sesión activa.
Future<bool> showDiscardSessionDialog(BuildContext context) =>
    showWorkoutConfirmDialog(
      context,
      title: '¿Descartar la sesión?',
      message:
          'Se perderán el cronómetro, las series y las notas de esta sesión.',
      confirmLabel: 'Descartar sesión',
      cancelLabel: 'Seguir entrenando',
    );

/// Aviso al finalizar con series sin completar, que no se guardan.
///
/// Glosario: «Finalizar entrenamiento», no «Finalizar sesión».
Future<bool> showFinishWithPendingSetsDialog(
  BuildContext context, {
  required int pendingSets,
}) => showWorkoutConfirmDialog(
  context,
  title: '¿Finalizar el entrenamiento?',
  message:
      '${pendingSets == 1 ? 'Se descartará 1 serie no completada' : 'Se descartarán $pendingSets series no completadas'}. '
      'Solo se guardan las series que marcaste como completadas.',
  confirmLabel: 'Finalizar',
  cancelLabel: 'Seguir entrenando',
  destructive: false,
);
