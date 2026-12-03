import 'package:flutter/widgets.dart';
import 'package:permission_handler/permission_handler.dart';

import 'permission_rationale.dart';

/// Resultado de pedir un permiso en contexto (regla 3 de la sección 4.2).
///
/// - [granted]: se puede usar la capacidad.
/// - [denied]: se negó, pero el sistema puede volver a preguntar.
/// - [permanentlyDenied]: el sistema ya no pregunta; la app explica cómo
///   activarlo y ofrece «Abrir ajustes» (`openAppSettings`).
/// - [dismissed]: la persona tocó «Ahora no» en la pantalla previa; no se
///   llamó al sistema y no se muestra ningún aviso.
enum PermissionOutcome { granted, denied, permanentlyDenied, dismissed }

/// Traduce el estado de `permission_handler` a los tres estados de la app.
/// `limited` y `provisional` (iOS) permiten usar la capacidad; `restricted`
/// (control parental o MDM) no se puede cambiar desde la app, así que se trata
/// como permanente.
PermissionOutcome outcomeFromStatus(PermissionStatus status) {
  return switch (status) {
    PermissionStatus.granted ||
    PermissionStatus.limited ||
    PermissionStatus.provisional => PermissionOutcome.granted,
    PermissionStatus.permanentlyDenied ||
    PermissionStatus.restricted => PermissionOutcome.permanentlyDenied,
    PermissionStatus.denied => PermissionOutcome.denied,
  };
}

/// Pide un permiso de `permission_handler` justo antes de la acción que lo
/// necesita:
///
/// 1. Si ya está concedido, no muestra nada.
/// 2. Si ya está denegado permanentemente, no muestra la pantalla previa (el
///    sistema no preguntaría) y devuelve [PermissionOutcome.permanentlyDenied].
/// 3. Si no, muestra la pantalla previa ([rationale]); con «Continuar» pide el
///    permiso al sistema y devuelve su resultado.
Future<PermissionOutcome> requestPermissionInContext({
  required BuildContext context,
  required PermissionRationale rationale,
  required Future<PermissionStatus> Function() status,
  required Future<PermissionStatus> Function() request,
}) async {
  final current = outcomeFromStatus(await status());
  if (current != PermissionOutcome.denied) return current;
  if (!context.mounted) return PermissionOutcome.dismissed;
  final accepted = await showPermissionRationaleDialog(context, rationale);
  if (!accepted) return PermissionOutcome.dismissed;
  return outcomeFromStatus(await request());
}
