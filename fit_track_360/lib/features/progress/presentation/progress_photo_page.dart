import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/permissions/permission_flow.dart';
import '../../../core/permissions/permission_rationale.dart';
import '../../../core/widgets/offline_banner.dart';
import '../../../core/widgets/permission_denied_notice.dart';
import '../../../design_system/components/page_header.dart';
import '../../../design_system/components/primary_button.dart';
import '../../../design_system/components/secondary_button.dart';
import '../../../design_system/templates/app_scaffold_template.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../../design_system/tokens/app_typography.dart';
import '../data/progress_photo_session_store.dart';
import '../data/progress_photos_api.dart';
import '../domain/progress_photo.dart';
import '../domain/progress_photos_repository.dart';
import 'state/progress_view_state.dart';
import 'widgets/photo_source_sheet.dart';
import 'widgets/progress_status_banner.dart';

/// Abre la cámara o la galería; sustituible en pruebas.
typedef PickProgressPhoto = Future<XFile?> Function(ImageSource source);

/// `/app/foto`: sube una foto de progreso y la registra en la sesión para que
/// aparezca en Progreso sin reiniciar la app.
class ProgressPhotoPage extends StatefulWidget {
  const ProgressPhotoPage({
    super.key,
    this.photos,
    this.apiClient,
    this.photoSession,
    this.pickPhoto,
    this.requestCameraPermission,
    this.cameraPermissionStatus,
    this.openSettings,
    this.connectivityService,
  });

  /// Sustituibles en pruebas.
  final ProgressPhotosRepository? photos;
  final ApiClient? apiClient;
  final ProgressPhotoSessionStore? photoSession;
  final PickProgressPhoto? pickPhoto;
  final Future<PermissionStatus> Function()? requestCameraPermission;

  /// Estado actual del permiso de cámara, sin preguntar; inyectable en
  /// pruebas. Decide si se muestra la pantalla previa.
  final Future<PermissionStatus> Function()? cameraPermissionStatus;

  /// Abre los ajustes de la app en el sistema; inyectable en pruebas.
  final Future<bool> Function()? openSettings;

  /// Fuente de conectividad del aviso sin conexión; inyectable en pruebas.
  final ConnectivityService? connectivityService;

  @override
  State<ProgressPhotoPage> createState() => _ProgressPhotoPageState();
}

enum _CameraDenial { none, denied, permanent }

class _ProgressPhotoPageState extends State<ProgressPhotoPage> {
  static const _maxWidth = 1280.0;
  static const _quality = 70;

  final ImagePicker _picker = ImagePicker();
  ApiClient? _ownedClient;
  late final ProgressPhotosRepository _photos;
  late final ProgressPhotoSessionStore _session;
  bool _busy = false;
  bool _saved = false;
  _CameraDenial _cameraDenial = _CameraDenial.none;
  String? _error;

  @override
  void initState() {
    super.initState();
    final implementation = ImagePickerPlatform.instance;
    if (implementation is ImagePickerAndroid) {
      implementation.useAndroidPhotoPicker = true;
    }
    _session = widget.photoSession ?? ProgressPhotoSessionStore.instance;
    if (widget.photos != null) {
      _photos = widget.photos!;
      _ownedClient = null;
    } else {
      final client = widget.apiClient ?? ApiClient();
      _ownedClient = widget.apiClient == null ? client : null;
      _photos = ProgressPhotosApi(client);
    }
  }

  @override
  void dispose() {
    _ownedClient?.dispose();
    super.dispose();
  }

  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/app');
    }
  }

  void _openComparison() {
    context.go(
      '/app/progreso/comparar',
      extra: comparisonFromPhotos(_session.photos) ?? const PhotoComparison(),
    );
  }

  Future<void> _openChoices() async {
    if (_busy) return;
    final source = await showPhotoSourceSheet(context);
    if (!mounted || source == null) return;
    switch (source) {
      case ImageSource.camera:
        await _pickFromCamera();
      case ImageSource.gallery:
        await _pickFromGallery();
    }
  }

  /// P1: pantalla previa, permiso del sistema y tres estados. «Ahora no» en
  /// la pantalla previa no muestra aviso: la galería sigue disponible.
  Future<void> _pickFromCamera() async {
    final outcome = await requestPermissionInContext(
      context: context,
      rationale: PermissionRationales.camera,
      status: widget.cameraPermissionStatus ?? () => Permission.camera.status,
      request: widget.requestCameraPermission ?? Permission.camera.request,
    );
    if (!mounted) return;
    switch (outcome) {
      case PermissionOutcome.granted:
        setState(() => _cameraDenial = _CameraDenial.none);
        await _pickAndUpload(ImageSource.camera);
      case PermissionOutcome.denied:
        setState(() {
          _error = null;
          _cameraDenial = _CameraDenial.denied;
        });
      case PermissionOutcome.permanentlyDenied:
        setState(() {
          _error = null;
          _cameraDenial = _CameraDenial.permanent;
        });
      case PermissionOutcome.dismissed:
        break;
    }
  }

  Future<void> _pickFromGallery() async {
    setState(() => _cameraDenial = _CameraDenial.none);
    await _pickAndUpload(ImageSource.gallery);
  }

  Future<XFile?> _pickImage(ImageSource source) => _picker.pickImage(
    source: source,
    maxWidth: _maxWidth,
    imageQuality: _quality,
  );

  Future<void> _pickAndUpload(ImageSource source) async {
    try {
      final picked = await (widget.pickPhoto ?? _pickImage)(source);
      if (picked == null || !mounted) return;
      setState(() {
        _busy = true;
        _saved = false;
        _error = null;
      });
      try {
        final meta = await _photos.upload(File(picked.path));
        if (!mounted) return;
        _session.add(meta);
        setState(() => _saved = true);
      } on SessionExpiredException {
        _session.clear();
        if (mounted) context.go('/login');
      } on ProgressPhotoUnavailableException {
        if (!mounted) return;
        setState(() => _error = 'Foto no disponible.');
      } on ProgressPhotoValidationException catch (error) {
        if (!mounted) return;
        setState(() => _error = error.message);
      } catch (_) {
        if (!mounted) return;
        setState(() => _error = 'No se pudo subir la foto. Intenta de nuevo.');
      }
    } on PlatformException {
      if (!mounted) return;
      setState(() {
        _error = source == ImageSource.camera
            ? 'No se pudo abrir la cámara. Intenta de nuevo.'
            : 'No se pudo abrir la galería. Intenta de nuevo.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.md,
                    0,
                  ),
                  child: PageHeader(title: 'Foto de progreso', onBack: _goBack),
                ),
                // Sin red la subida fallaría: se avisa antes de intentarlo.
                // El propio aviso vuelve a consultar la conexión.
                OfflineBanner(
                  service: widget.connectivityService,
                  onRetry: () {},
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      0,
                      AppSpacing.md,
                      AppSpacing.lg,
                    ),
                    children: _body(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _body() {
    return [
      const SizedBox(height: AppSpacing.sm),
      Text(
        'Toma o elige una foto para comparar tu avance. Se reduce antes de '
        'subirla y solo tú puedes verla.',
        style: AppTypography.body.copyWith(color: AppColors.textSecondary),
      ),
      const SizedBox(height: AppSpacing.lg),
      if (_saved) ...[
        const ProgressStatusBanner(
          title: 'Foto guardada',
          message: 'Ya aparece en tu comparación de progreso.',
          tone: ProgressFeedbackTone.success,
        ),
        const SizedBox(height: AppSpacing.md),
        PrimaryButton(label: 'Ver comparación', onPressed: _openComparison),
        const SizedBox(height: AppSpacing.sm),
        SecondaryButton(
          label: 'Agregar otra foto',
          expand: true,
          onPressed: _busy ? null : _openChoices,
        ),
      ] else
        PrimaryButton(
          label: _busy ? 'Subiendo…' : 'Agregar foto',
          onPressed: _busy ? null : _openChoices,
        ),
      if (_cameraDenial != _CameraDenial.none) ...[
        const SizedBox(height: AppSpacing.md),
        PermissionDeniedNotice(
          title: 'Permiso de cámara denegado',
          message: _cameraDenial == _CameraDenial.permanent
              ? 'El sistema ya no pregunta por la cámara. Para usarla, toca '
                    '«Abrir ajustes» y activa Cámara para FitTrack360. '
                    'Mientras, puedes elegir una foto de la galería.'
              : 'Puedes elegir una foto de la galería o volver a intentarlo '
                    'con la cámara y permitir el acceso.',
          icon: Icons.no_photography_outlined,
          actionLabel: 'Elegir de la galería',
          onAction: _busy ? null : _pickFromGallery,
          secondaryActionLabel: _cameraDenial == _CameraDenial.permanent
              ? 'Abrir ajustes'
              : 'Reintentar con la cámara',
          onSecondaryAction: _busy
              ? null
              : _cameraDenial == _CameraDenial.permanent
              ? () => (widget.openSettings ?? openAppSettings)()
              : _pickFromCamera,
        ),
      ],
      if (_error != null) ...[
        const SizedBox(height: AppSpacing.md),
        ProgressStatusBanner(
          message: _error!,
          tone: ProgressFeedbackTone.error,
        ),
      ],
    ];
  }
}
