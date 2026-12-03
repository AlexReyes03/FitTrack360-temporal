import 'package:flutter/material.dart';

import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_radii.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/tokens/app_typography.dart';
import '../../../auth/data/auth_api.dart';
import '../state/progress_view_state.dart';
import 'progress_section_shell.dart';

/// Lista Liquid Glass con historial de peso y diferencia frente a la semana previa.
class ProgressHistoryCard extends StatelessWidget {
  const ProgressHistoryCard({
    super.key,
    required this.status,
    required this.entries,
    this.onRetry,
    this.errorMessage = apiNetworkErrorMessage,
  });

  final ProgressSectionStatus status;
  final List<ProgressHistoryEntry> entries;
  final VoidCallback? onRetry;

  /// Motivo de la falla con el texto del glosario (QA-16, N-03); el título
  /// de la sección ya dice qué no se pudo cargar.
  final String errorMessage;

  @override
  Widget build(BuildContext context) {
    final effectiveStatus =
        status == ProgressSectionStatus.data && entries.isEmpty
        ? ProgressSectionStatus.empty
        : status;

    return ProgressSectionShell(
      title: 'Historial de registros',
      subtitle: 'Comparado contra la semana previa',
      status: effectiveStatus,
      emptyTitle: 'Sin registros anteriores',
      emptyDescription:
          'Tus mediciones de peso y su variación semanal aparecerán aquí.',
      emptyIcon: Icons.history_rounded,
      loadingMessage: 'Cargando historial…',
      errorMessage: errorMessage,
      onRetry: onRetry,
      skeletonLines: 4,
      child: Column(
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            _HistoryRow(entry: entries[i]),
            if (i < entries.length - 1) const SizedBox(height: AppSpacing.xs),
          ],
        ],
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.entry});

  final ProgressHistoryEntry entry;

  /// Variación semanal en la unidad elegida; «Sin cambio» si redondea a 0.
  String _formatDiff(double? diff) {
    if (diff == null) return 'Base';
    if (!_changed(diff)) return 'Sin cambio';
    return '${entry.units.formatWeightDelta(diff)} vs sem. ant.';
  }

  bool _changed(double? diff) =>
      diff != null && entry.units.weightFromKg(diff).abs() >= 0.05;

  @override
  Widget build(BuildContext context) {
    final diffText = _formatDiff(entry.weeklyDiffKg);
    final isPositiveTrend = _changed(entry.weeklyDiffKg);
    final weightText = entry.units.formatWeight(entry.weightKg);
    final note = entry.note;

    // Una sola parada del lector de pantalla por registro, con su resumen.
    return Semantics(
      container: true,
      label: [
        entry.dateLabel,
        weightText,
        diffText,
        if (note != null && note.isNotEmpty) note,
      ].join(', '),
      excludeSemantics: true,
      child: _card(diffText, isPositiveTrend, weightText),
    );
  }

  Widget _card(String diffText, bool isPositiveTrend, String weightText) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.base,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.inner),
        color: AppColors.controlFillIdle,
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.dateLabel,
                  style: AppTypography.label.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
                if (entry.note != null && entry.note!.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.hairline),
                  Text(
                    entry.note!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.meta.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                weightText,
                style: AppTypography.cardTitle.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AppColors.accentWhite,
                ),
              ),
              const SizedBox(height: AppSpacing.xxs),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs,
                  vertical: AppSpacing.hairline,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadii.badge),
                  color: isPositiveTrend
                      ? AppColors.glassDivider
                      : AppColors.glassTileFill,
                  border: Border.all(color: AppColors.glassBorder),
                ),
                child: Text(
                  diffText,
                  style: AppTypography.micro.copyWith(
                    letterSpacing: 0,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
