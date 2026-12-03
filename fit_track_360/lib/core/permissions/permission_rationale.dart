import 'package:flutter/material.dart';

import '../../design_system/components/glass_dialog.dart';
import '../../design_system/components/primary_button.dart';
import '../../design_system/components/secondary_button.dart';
import '../../design_system/tokens/app_colors.dart';
import '../../design_system/tokens/app_spacing.dart';
import '../../design_system/tokens/app_typography.dart';

/// Texto de la pantalla previa a un permiso (regla 2 de la sección 4.2 del
/// enunciado): qué se usa, para qué y qué pasa si se niega.
///
/// Los textos de cada capacidad viven en [PermissionRationales] y son los
/// mismos que documenta `docs/permisos.md`.
class PermissionRationale {
  const PermissionRationale({
    required this.title,
    required this.uses,
    required this.purpose,
    required this.ifDenied,
    required this.icon,
  });

  final String title;

  /// Qué se usa del dispositivo.
  final String uses;

  /// Para qué se usa en FitTrack360.
  final String purpose;

  /// Qué pasa si la persona no lo permite (alternativa).
  final String ifDenied;

  final IconData icon;
}

/// Textos de la pantalla previa por capacidad (P1, P2, P3 y O1).
///
/// O5 (pasos) explica el permiso en la propia tarjeta de Inicio antes de
/// «Mostrar mis pasos»; O7 y O10 no piden permisos.
abstract final class PermissionRationales {
  static const camera = PermissionRationale(
    title: '¿Usar la cámara?',
    uses: 'La cámara de tu teléfono, solo mientras tomas la foto.',
    purpose:
        'Tomar una foto de tu progreso para compararla con el tiempo. Se '
        'reduce antes de subirla y solo tú puedes verla.',
    ifDenied:
        'Puedes elegir una foto de la galería o guardar tu medición sin foto.',
    icon: Icons.photo_camera_outlined,
  );

  static const location = PermissionRationale(
    title: '¿Usar tu ubicación?',
    uses:
        'Tu ubicación aproximada (no la exacta), una sola vez y solo cuando '
        'tocas «Usar ubicación actual».',
    purpose:
        'Guardar en qué zona o gimnasio entrenaste, solo en esta sesión de '
        'entrenamiento.',
    ifDenied:
        'Puedes escribir la zona a mano o guardar la sesión sin ubicación.',
    icon: Icons.place_outlined,
  );

  static const notifications = PermissionRationale(
    title: '¿Permitir notificaciones?',
    uses: 'Las notificaciones de tu teléfono, una vez al día a las 20:00.',
    purpose:
        'Recordarte entrenar o registrar tu comida para no perder tu '
        'constancia.',
    ifDenied:
        'El recordatorio sigue activo y te lo mostramos en Inicio si abres '
        'la app a partir de las 20:00.',
    icon: Icons.notifications_outlined,
  );

  static const biometrics = PermissionRationale(
    title: '¿Usar tu huella o rostro?',
    uses:
        'Face ID o tu huella, a través del sistema. Ningún dato biométrico '
        'sale del dispositivo; la app solo recibe si se confirmó o no.',
    purpose:
        'Confirmar que eres tú antes de una acción sensible, como eliminar tu '
        'cuenta.',
    ifDenied:
        'La opción sigue desactivada y confirmas como siempre, con el diálogo '
        'de la app.',
    icon: Icons.fingerprint_rounded,
  );
}

/// Muestra la pantalla previa y devuelve `true` si la persona toca
/// «Continuar». Cerrar con el velo, «Atrás» o «Ahora no» devuelve `false` y
/// no se pide el permiso al sistema.
Future<bool> showPermissionRationaleDialog(
  BuildContext context,
  PermissionRationale rationale,
) async {
  final accepted = await showGlassDialog<bool>(
    context: context,
    builder: (dialogContext) => GlassDialog(
      title: rationale.title,
      content: _RationaleBody(rationale: rationale),
      actions: [
        PrimaryButton(
          key: const Key('permission-rationale-continue'),
          label: 'Continuar',
          onPressed: () => Navigator.of(dialogContext).pop(true),
        ),
        SecondaryButton(
          key: const Key('permission-rationale-cancel'),
          label: 'Ahora no',
          expand: true,
          onPressed: () => Navigator.of(dialogContext).pop(false),
        ),
      ],
    ),
  );
  return accepted ?? false;
}

class _RationaleBody extends StatelessWidget {
  const _RationaleBody({required this.rationale});

  final PermissionRationale rationale;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _RationaleRow(
          icon: rationale.icon,
          label: 'Qué usamos',
          text: rationale.uses,
        ),
        const SizedBox(height: AppSpacing.sm),
        _RationaleRow(
          icon: Icons.task_alt_rounded,
          label: 'Para qué',
          text: rationale.purpose,
        ),
        const SizedBox(height: AppSpacing.sm),
        _RationaleRow(
          icon: Icons.alt_route_rounded,
          label: 'Si no lo permites',
          text: rationale.ifDenied,
        ),
      ],
    );
  }
}

class _RationaleRow extends StatelessWidget {
  const _RationaleRow({
    required this.icon,
    required this.label,
    required this.text,
  });

  final IconData icon;
  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Icon(icon, size: 20, color: AppColors.textSecondary),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppTypography.label),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  text,
                  style: AppTypography.body.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
