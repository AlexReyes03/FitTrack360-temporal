import 'package:flutter/material.dart';

import '../../../../design_system/components/glass_surface.dart';
import '../../../../design_system/components/secondary_button.dart';
import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_radii.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/tokens/app_typography.dart';
import 'tracker_controls.dart';

/// Modo visual de ubicación para la sesión (P2).
enum TrackerLocationMode { gps, manualZone }

/// Sección P2 al final del tracker: selector visual GPS vs zona manual (solo UI).
class TrackerLocationSection extends StatelessWidget {
  const TrackerLocationSection({
    super.key,
    required this.mode,
    required this.manualZoneController,
    this.gpsStatusLabel = 'Sin ubicación capturada todavía',
    this.onModeChanged,
    this.onRequestGps,
    this.onManualZoneChanged,
    this.notice,
    this.hasGpsLocation = false,
    this.onClearGps,
  });

  final TrackerLocationMode mode;
  final TextEditingController manualZoneController;
  final String gpsStatusLabel;
  final ValueChanged<TrackerLocationMode>? onModeChanged;
  final VoidCallback? onRequestGps;
  final ValueChanged<String>? onManualZoneChanged;

  /// Aviso de permiso denegado o GPS apagado, con su alternativa (P2).
  final Widget? notice;

  /// Hay una ubicación GPS capturada que se puede quitar.
  final bool hasGpsLocation;
  final VoidCallback? onClearGps;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.place_outlined,
                size: 18,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: AppSpacing.xxs),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Ubicación de entrenamiento',
                    style: AppTypography.sectionTitle,
                  ),
                ),
              ),
              const TrackerTagChip(label: 'Opcional'),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Elige si deseas registrar el lugar por GPS (ubicación '
            'aproximada, solo al tocar «Usar ubicación actual») o escribir '
            'la zona manualmente.',
            style: AppTypography.caption,
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: SecondaryButton(
                  label: 'GPS',
                  icon: Icons.my_location_rounded,
                  size: SecondaryButtonSize.compact,
                  expand: true,
                  selected: mode == TrackerLocationMode.gps,
                  onPressed: onModeChanged == null
                      ? null
                      : () => onModeChanged!(TrackerLocationMode.gps),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: SecondaryButton(
                  label: 'Zona manual',
                  icon: Icons.edit_location_alt_outlined,
                  size: SecondaryButtonSize.compact,
                  expand: true,
                  selected: mode == TrackerLocationMode.manualZone,
                  onPressed: onModeChanged == null
                      ? null
                      : () => onModeChanged!(TrackerLocationMode.manualZone),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (mode == TrackerLocationMode.gps)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.option),
                color: AppColors.glassTileFill,
                border: Border.all(color: AppColors.glassBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(gpsStatusLabel, style: AppTypography.caption),
                  const SizedBox(height: AppSpacing.xs),
                  SecondaryButton(
                    label: 'Usar ubicación actual',
                    icon: Icons.gps_fixed_rounded,
                    size: SecondaryButtonSize.compact,
                    onPressed: onRequestGps,
                  ),
                  if (hasGpsLocation && onClearGps != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    SecondaryButton(
                      key: const Key('tracker-clear-gps'),
                      label: 'Quitar ubicación',
                      icon: Icons.location_off_outlined,
                      size: SecondaryButtonSize.compact,
                      onPressed: onClearGps,
                    ),
                  ],
                  if (notice != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    notice!,
                  ],
                ],
              ),
            )
          else
            TextField(
              controller: manualZoneController,
              onChanged: onManualZoneChanged,
              // Mismo limite que `location` en CreateWorkoutDto (MaxLength 120).
              maxLength: 120,
              // Último campo del tracker: «Listo» cierra el teclado.
              textInputAction: TextInputAction.done,
              textCapitalization: TextCapitalization.sentences,
              style: AppTypography.body,
              cursorColor: AppColors.accentWhite,
              decoration: InputDecoration(
                hintText: 'Ej. Gimnasio Norte',
                counterText: '',
                hintStyle: AppTypography.body.copyWith(
                  color: AppColors.textMuted,
                ),
                filled: true,
                fillColor: AppColors.inputFill,
                contentPadding: const EdgeInsets.all(AppSpacing.sm),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadii.input),
                  borderSide: const BorderSide(color: AppColors.inputBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadii.input),
                  borderSide: const BorderSide(
                    color: AppColors.inputBorderFocused,
                    width: 1.5,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
