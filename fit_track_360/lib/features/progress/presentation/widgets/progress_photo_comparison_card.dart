import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_radii.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../data/progress_photos_api.dart';
import '../state/progress_view_state.dart';
import 'progress_section_shell.dart';

/// Tarjeta Liquid Glass de comparación visual antes/después (Inicial vs Actual).
class ProgressPhotoComparisonCard extends StatelessWidget {
  const ProgressPhotoComparisonCard({
    super.key,
    required this.status,
    this.initialSlot,
    this.currentSlot,
    this.onCompareFullScreen,
    this.onAddPhoto,
    this.onRetry,
    this.photoLoader,
  });

  final ProgressSectionStatus status;
  final ProgressPhotoPreviewSlot? initialSlot;
  final ProgressPhotoPreviewSlot? currentSlot;
  final VoidCallback? onCompareFullScreen;
  final VoidCallback? onAddPhoto;
  final VoidCallback? onRetry;

  /// Carga los bytes de cada miniatura por `photoId`. Sin él (maqueta) se
  /// muestra un marcador.
  final ProgressPhotoLoader? photoLoader;

  @override
  Widget build(BuildContext context) {
    final hasAnyPhoto = initialSlot != null || currentSlot != null;
    final effectiveStatus = status == ProgressSectionStatus.data && !hasAnyPhoto
        ? ProgressSectionStatus.empty
        : status;

    return ProgressSectionShell(
      title: 'Comparación de fotos',
      // Neutro respecto al layout: en pantallas angostas las fotos se apilan.
      subtitle: 'Tu foto inicial y la más reciente',
      status: effectiveStatus,
      emptyTitle: 'Sin fotos para comparar',
      emptyDescription:
          'Agrega una foto inicial y una reciente para comparar tu avance.',
      emptyActionLabel: onAddPhoto == null ? null : 'Agregar foto',
      onEmptyAction: onAddPhoto,
      errorMessage: 'No se pudo cargar la comparación de fotos.',
      onRetry: onRetry,
      skeletonHeight: 184,
      trailing:
          effectiveStatus == ProgressSectionStatus.data &&
              onCompareFullScreen != null
          ? ProgressGlassActionPill(
              label: 'Ver detalle',
              onPressed: onCompareFullScreen,
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final initialTile = _PhotoComparisonSlotTile(
                fallbackLabel: 'Inicial',
                slot: initialSlot,
                onAddPhoto: onAddPhoto,
                photoLoader: photoLoader,
              );
              final currentTile = _PhotoComparisonSlotTile(
                fallbackLabel: 'Actual',
                slot: currentSlot,
                onAddPhoto: onAddPhoto,
                photoLoader: photoLoader,
              );

              if (constraints.maxWidth < 320) {
                return Column(
                  children: [
                    initialTile,
                    const SizedBox(height: AppSpacing.sm),
                    currentTile,
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: initialTile),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: currentTile),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PhotoComparisonSlotTile extends StatelessWidget {
  const _PhotoComparisonSlotTile({
    required this.fallbackLabel,
    required this.slot,
    this.onAddPhoto,
    this.photoLoader,
  });

  final String fallbackLabel;
  final ProgressPhotoPreviewSlot? slot;
  final VoidCallback? onAddPhoto;
  final ProgressPhotoLoader? photoLoader;

  @override
  Widget build(BuildContext context) {
    final hasPhoto = slot != null;
    final photoId = slot?.photoId;
    final loader = photoLoader;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.inner),
        color: AppColors.controlFillIdle,
        border: Border.all(
          color: hasPhoto ? AppColors.glassBorderStrong : AppColors.glassBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                  color: Colors.white.withValues(alpha: 0.10),
                  border: Border.all(color: AppColors.glassBorder),
                ),
                child: Text(
                  slot?.label ?? fallbackLabel,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const Spacer(),
              if (slot != null)
                Text(
                  slot!.weightLabel,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          AspectRatio(
            aspectRatio: 3 / 4,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.option),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: hasPhoto ? 0.12 : 0.05),
                    Colors.white.withValues(alpha: 0.02),
                  ],
                ),
                border: Border.all(color: AppColors.glassBorder),
              ),
              clipBehavior: Clip.antiAlias,
              child: photoId != null && loader != null
                  ? _ComparisonThumbnail(
                      key: ValueKey('comparison-thumbnail-$photoId'),
                      photoId: photoId,
                      loader: loader,
                      semanticLabel:
                          'Foto ${slot!.label.toLowerCase()} del '
                          '${slot!.dateLabel}',
                    )
                  : Center(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              hasPhoto
                                  ? Icons.person_outline_rounded
                                  : Icons.add_photo_alternate_outlined,
                              size: 32,
                              color: hasPhoto
                                  ? AppColors.textPrimary
                                  : AppColors.textMuted,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              hasPhoto
                                  ? (slot!.caption ?? 'Foto registrada')
                                  : 'Sin foto aún',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            if (!hasPhoto && onAddPhoto != null) ...[
                              const SizedBox(height: 8),
                              ProgressGlassActionPill(
                                label: 'Agregar',
                                onPressed: onAddPhoto,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            slot?.dateLabel ?? 'Pendiente',
            style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

/// Miniatura real de la comparación: carga los bytes una vez por `photoId`.
class _ComparisonThumbnail extends StatefulWidget {
  const _ComparisonThumbnail({
    super.key,
    required this.photoId,
    required this.loader,
    required this.semanticLabel,
  });

  final String photoId;
  final ProgressPhotoLoader loader;
  final String semanticLabel;

  @override
  State<_ComparisonThumbnail> createState() => _ComparisonThumbnailState();
}

class _ComparisonThumbnailState extends State<_ComparisonThumbnail> {
  late Future<Uint8List> _bytes;

  @override
  void initState() {
    super.initState();
    _bytes = widget.loader.load(widget.photoId);
  }

  @override
  void didUpdateWidget(covariant _ComparisonThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.photoId != widget.photoId ||
        oldWidget.loader != widget.loader) {
      _bytes = widget.loader.load(widget.photoId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: _bytes,
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (snapshot.hasError || (snapshot.hasData && bytes!.isEmpty)) {
          return const _ThumbnailFailure();
        }
        if (bytes == null) {
          return const Center(
            child: SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.accentWhite,
              ),
            ),
          );
        }
        return Image.memory(
          bytes,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          semanticLabel: widget.semanticLabel,
          errorBuilder: (context, error, stackTrace) =>
              const _ThumbnailFailure(),
        );
      },
    );
  }
}

class _ThumbnailFailure extends StatelessWidget {
  const _ThumbnailFailure();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.broken_image_outlined,
              color: AppColors.textMuted,
              size: 28,
            ),
            SizedBox(height: 4),
            Text(
              'No se pudo cargar la foto.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
