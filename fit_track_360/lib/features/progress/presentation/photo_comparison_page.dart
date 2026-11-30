import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/async_state.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/widgets/offline_banner.dart';
import '../../../core/widgets/remote_state_views.dart';
import '../../../design_system/templates/app_scaffold_template.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../../design_system/tokens/app_typography.dart';
import '../data/progress_photos_api.dart';
import '../domain/progress_photo.dart';
import 'widgets/comparison_photo_tile.dart';

class PhotoComparisonPage extends StatefulWidget {
  const PhotoComparisonPage({
    super.key,
    required this.state,
    this.loader,
    this.onRetry,
    this.fallbackLocation = '/app',
    this.connectivityService,
  });

  final AsyncState<PhotoComparison> state;
  final ProgressPhotoLoader? loader;
  final VoidCallback? onRetry;
  final String fallbackLocation;

  /// Fuente de conectividad del banner offline; inyectable en pruebas.
  final ConnectivityService? connectivityService;

  @override
  State<PhotoComparisonPage> createState() => _PhotoComparisonPageState();
}

class _PhotoComparisonPageState extends State<PhotoComparisonPage> {
  late final ApiClient? _ownedClient;
  late final ProgressPhotoLoader _loader;

  @override
  void initState() {
    super.initState();
    _ownedClient = widget.loader == null ? ApiClient() : null;
    _loader = widget.loader ?? ProgressPhotosApi(_ownedClient!);
  }

  @override
  void dispose() {
    _ownedClient?.dispose();
    super.dispose();
  }

  void _goBack() {
    if (context.canPop()) {
      context.pop();
      return;
    }
    context.go(widget.fallbackLocation);
  }

  void _openAddPhoto() => context.push('/app/foto');

  void _handleSessionExpired() {
    if (mounted) context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffoldTemplate(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSpacing.contentMaxWidth,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _header(),
                OfflineBanner(
                  service: widget.connectivityService,
                  onRetry: () => widget.onRetry?.call(),
                ),
                Expanded(
                  child: widget.state.when(
                    loading: () => _centered(
                      const RemoteLoadingView(message: 'Cargando fotos...'),
                    ),
                    data: (comparison) =>
                        comparison.isEmpty ? _empty() : _content(comparison),
                    error: (error, stackTrace) => _error(),
                    empty: _empty,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: _goBack,
            tooltip: 'Volver',
            icon: const Icon(Icons.arrow_back, color: AppColors.textSecondary),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text('Comparación de fotos', style: AppTypography.pageTitle),
          ),
        ],
      ),
    );
  }

  Widget _content(PhotoComparison comparison) {
    final initial = comparison.initial;
    final current = comparison.current;

    Widget tile(ProgressPhotoRef photo, String label) {
      return ComparisonPhotoTile(
        label: label,
        photo: photo,
        loader: _loader,
        onSessionExpired: _handleSessionExpired,
      );
    }

    if (initial == null || current == null) {
      final photo = initial ?? current!;
      final label = initial == null ? 'Actual' : 'Inicial';
      return ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          AppSpacing.lg,
        ),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: tile(photo, label),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Agrega otra foto para comparar tu avance.',
            textAlign: TextAlign.center,
            style: AppTypography.body.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.xs),
          Center(
            child: TextButton(
              onPressed: _openAddPhoto,
              child: const Text(
                'Agregar foto',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.lg,
      ),
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final initialTile = tile(initial, 'Inicial');
            final currentTile = tile(current, 'Actual');

            if (constraints.maxWidth < 360) {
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
    );
  }

  Widget _empty() {
    return _centered(
      RemoteEmptyView(
        icon: Icons.photo_library_outlined,
        title: 'Sin fotos para comparar',
        message: 'Aún no hay fotos de progreso para comparar.',
        actionLabel: 'Agregar foto',
        onAction: _openAddPhoto,
      ),
    );
  }

  Widget _error() {
    return _centered(
      RemoteErrorView(
        title: 'No se pudo cargar la comparación',
        message: 'No se pudieron cargar las fotos.',
        onRetry: widget.onRetry,
      ),
    );
  }

  Widget _centered(Widget state) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: state,
      ),
    );
  }
}
