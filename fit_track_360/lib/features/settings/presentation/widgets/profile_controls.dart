import 'package:flutter/material.dart';

import '../../../../core/widgets/remote_state_views.dart';
import '../../../../design_system/components/status_banner.dart';
import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_radii.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/tokens/app_typography.dart';
import '../profile_view_model.dart';

// Controles glass de Perfil (UX-11). Son locales a la feature mientras el DS
// no tenga fila, interruptor ni selector segmentado propios. Los avisos usan
// `StatusBanner` y los botones secundarios `SecondaryButton` del DS (#222).

/// Área táctil mínima accesible (#226).
const double _minTapTarget = 48;

final TextStyle _rowTitle = AppTypography.cardTitle.copyWith(
  fontWeight: FontWeight.w600,
);
final TextStyle _rowSubtitle = AppTypography.bannerBody.copyWith(
  color: AppColors.textSecondary,
);

/// Fila con título, descripción e interruptor monocromo. Toda la fila es
/// tocable; [onChanged] null la deshabilita.
class ProfileSwitchRow extends StatelessWidget {
  const ProfileSwitchRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return MergeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => onChanged!(!value) : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: _minTapTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: _rowTitle),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(subtitle, style: _rowSubtitle),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Material(
                  type: MaterialType.transparency,
                  child: Switch(
                    value: value,
                    onChanged: onChanged,
                    activeThumbColor: AppColors.textOnAccent,
                    activeTrackColor: AppColors.accentWhite,
                    inactiveThumbColor: AppColors.accentSilver,
                    inactiveTrackColor: AppColors.controlFillIdle,
                    trackOutlineColor: WidgetStateProperty.all(
                      AppColors.glassBorderStrong,
                    ),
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

/// Selector segmentado de dos o más opciones (estilo OptionTile).
class ProfileSegmentedSelector<T> extends StatelessWidget {
  const ProfileSegmentedSelector({
    super.key,
    required this.label,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
  });

  final String label;
  final List<T> values;
  final T selected;
  final String Function(T value) labelOf;

  /// null mientras se guarda otra preferencia.
  final ValueChanged<T>? onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: _rowTitle),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              for (final (index, value) in values.indexed) ...[
                if (index > 0) const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: _SegmentOption(
                    label: labelOf(value),
                    selected: value == selected,
                    onTap: onSelected == null || value == selected
                        ? null
                        : () => onSelected!(value),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _SegmentOption extends StatelessWidget {
  const _SegmentOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      // Un nodo por opción con su estado «seleccionado» (QA-11).
      container: true,
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          // QA-11/#226: cada opción mide al menos 48 dp de alto.
          constraints: const BoxConstraints(minHeight: _minTapTarget),
          padding: const EdgeInsets.symmetric(
            vertical: AppSpacing.sm,
            horizontal: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.option),
            gradient: selected
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AppColors.glassFillSelected,
                      AppColors.accentSilver.withValues(alpha: 0.06),
                    ],
                  )
                : null,
            color: selected ? null : AppColors.glassTileFill,
            border: Border.all(
              color: selected
                  ? AppColors.glassBorderPressed
                  : AppColors.glassDivider,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (selected) ...[
                const Icon(
                  Icons.check_rounded,
                  size: 16,
                  color: AppColors.accentWhite,
                ),
                const SizedBox(width: AppSpacing.xxs),
              ],
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.label.copyWith(
                    color: selected ? AppColors.accentWhite : AppColors.zinc200,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fila de acción (exportar, aviso, eliminar). Con [busy] muestra un
/// indicador y no responde a toques.
class ProfileActionRow extends StatelessWidget {
  const ProfileActionRow({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.busy = false,
    this.destructive = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool busy;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? AppColors.dangerText : AppColors.textPrimary;
    return Semantics(
      container: true,
      button: true,
      enabled: onTap != null && !busy,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: busy ? null : onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: _minTapTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Row(
              children: [
                Icon(
                  icon,
                  color: destructive
                      ? AppColors.dangerText
                      : AppColors.textSecondary,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(label, style: _rowTitle.copyWith(color: color)),
                ),
                if (busy)
                  // La etiqueta ya dice «…ando»: el indicador no se anuncia.
                  const RemoteLoadingIndicator(size: 18, semanticLabel: null)
                else
                  const Icon(Icons.chevron_right, color: AppColors.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Aviso junto a la acción con el `StatusBanner` del DS: éxito en neutro con
/// palomita, aviso en ámbar y error en rojo.
class ProfileFeedbackBanner extends StatelessWidget {
  const ProfileFeedbackBanner({super.key, required this.feedback, this.action});

  final ProfileFeedback feedback;

  /// Acción opcional bajo el texto (p. ej. «Abrir ajustes»).
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final variant = switch (feedback.kind) {
      ProfileFeedbackKind.success => StatusBannerVariant.success,
      ProfileFeedbackKind.warning => StatusBannerVariant.warning,
      ProfileFeedbackKind.error => StatusBannerVariant.danger,
    };
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: StatusBanner(
        variant: variant,
        message: feedback.text,
        action: action,
      ),
    );
  }
}
