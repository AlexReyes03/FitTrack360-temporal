import 'dart:async';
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
import '../../../design_system/components/app_snack_bar.dart';
import '../../../design_system/components/status_banner.dart';
import '../data/progress_metrics_api.dart';
import '../data/progress_photo_session_store.dart';
import '../data/progress_photos_api.dart';
import '../domain/progress_photo.dart';
import 'progress_page.dart';
import 'progress_view_model.dart';
import 'state/progress_view_state.dart';
import 'widgets/photo_source_sheet.dart';

/// Ruta de la pestaña Progreso en el shell (`router.dart`).
const progressRoute = '/app/progreso';

/// Abre la cámara o la galería; sustituible en pruebas.
typedef PickCheckInPhoto = Future<XFile?> Function(ImageSource source);

/// Pide el permiso de cámara; sustituible en pruebas.
typedef RequestCameraPermission = Future<PermissionStatus> Function();

/// Host de [ProgressPage]: cablea fotos `/photos` y métricas `/progress`.
class ProgressShellPage extends StatefulWidget {
  const ProgressShellPage({
    super.key,
    this.viewModel,
    this.apiClient,
    this.pickCheckInPhoto,
    this.requestCameraPermission,
    this.cameraPermissionStatus,
    this.openSettings,
    this.photoSession,
    this.photoLoader,
    this.connectivityService,
  });

  final ProgressViewModel? viewModel;
  final ApiClient? apiClient;
  final PickCheckInPhoto? pickCheckInPhoto;
  final RequestCameraPermission? requestCameraPermission;

  /// Estado del permiso de cámara sin preguntar (decide la pantalla previa).
  final RequestCameraPermission? cameraPermissionStatus;

  /// Abre los ajustes de la app en el sistema; inyectable en pruebas.
  final Future<bool> Function()? openSettings;

  /// Fotos de la sesión compartidas con `/app/foto`. Por defecto el registro
  /// global de la app; solo se usa si el shell crea su propio ViewModel.
  final ProgressPhotoSessionStore? photoSession;

  /// Miniaturas de la comparación. Por defecto `ProgressPhotosApi` con el
  /// cliente del shell.
  final ProgressPhotoLoader? photoLoader;

  /// Fuente de conectividad del aviso sin conexión; inyectable en pruebas.
  final ConnectivityService? connectivityService;

  @override
  State<ProgressShellPage> createState() => _ProgressShellPageState();
}

class _ProgressShellPageState extends State<ProgressShellPage> {
  late final ApiClient? _ownedClient;
  late final ProgressViewModel _vm;
  late final bool _ownsVm;
  ProgressPhotoSessionStore? _ownedPhotoSession;
  ProgressPhotoLoader? _photoLoader;
  final ImagePicker _picker = ImagePicker();
  StreamSubscription<bool>? _connectivitySubscription;
  GoRouter? _router;
  String? _lastPath;

  // Mismas opciones que ProgressPhotoPage (P1, docs/permisos.md).
  static const _maxWidth = 1280.0;
  static const _quality = 70;

  @override
  void initState() {
    super.initState();
    final implementation = ImagePickerPlatform.instance;
    if (implementation is ImagePickerAndroid) {
      implementation.useAndroidPhotoPicker = true;
    }
    if (widget.viewModel != null) {
      _vm = widget.viewModel!;
      _ownsVm = false;
      _ownedClient = null;
      final client = widget.apiClient;
      _photoLoader =
          widget.photoLoader ??
          (client == null ? null : ProgressPhotosApi(client));
    } else {
      final client = widget.apiClient ?? ApiClient();
      _ownedClient = widget.apiClient == null ? client : null;
      _ownedPhotoSession =
          widget.photoSession ?? ProgressPhotoSessionStore.instance;
      final photosApi = ProgressPhotosApi(client);
      _photoLoader = widget.photoLoader ?? photosApi;
      _vm = ProgressViewModel(
        photos: photosApi,
        metrics: ProgressMetricsApi(client),
        photoSession: _ownedPhotoSession,
      );
      _ownsVm = true;
    }
    _vm.addListener(_onVm);
    _vm.reloadMetrics();
    // QA-16 (N-03): si la app arrancó sin red, Progreso se recupera solo al
    // volver la conexión (sin tocar «Reintentar»).
    _connectivitySubscription =
        (widget.connectivityService ?? ConnectivityService()).onStatusChange
            .listen((online) {
              if (online && mounted) unawaited(_vm.recover());
            }, onError: (_) {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final router = GoRouter.maybeOf(context);
    if (router == _router) return;
    _router?.routerDelegate.removeListener(_onRouteChanged);
    _router = router;
    _lastPath = _currentPath();
    router?.routerDelegate.addListener(_onRouteChanged);
  }

  /// Ruta visible en primer plano, incluidas las abiertas con `push`.
  String? _currentPath() {
    final delegate = _router?.routerDelegate;
    if (delegate == null || delegate.currentConfiguration.isEmpty) return null;
    return delegate.state.uri.path;
  }

  /// QA-16 (N-03): al volver a Progreso desde otra pestaña, una carga que
  /// falló (p. ej. al abrir la app sin backend) se repite sola, como en
  /// Entrenamientos y Notificaciones.
  void _onRouteChanged() {
    final path = _currentPath();
    final previous = _lastPath;
    _lastPath = path;
    if (path == progressRoute && previous != progressRoute && mounted) {
      unawaited(_vm.recover());
    }
  }

  void _onVm() {
    if (_vm.sessionExpired && mounted) {
      // Otra cuenta podría iniciar sesión: no conservar fotos de esta.
      _ownedPhotoSession?.clear();
      context.go('/login');
    }
  }

  @override
  void dispose() {
    _router?.routerDelegate.removeListener(_onRouteChanged);
    _connectivitySubscription?.cancel();
    _vm.removeListener(_onVm);
    if (_ownsVm) _vm.dispose();
    _ownedClient?.dispose();
    super.dispose();
  }

  Future<XFile?> _pickImage(ImageSource source) => _picker.pickImage(
    source: source,
    maxWidth: _maxWidth,
    imageQuality: _quality,
  );

  void _showSnack(String message) {
    showAppSnackBar(
      context,
      message: message,
      variant: StatusBannerVariant.warning,
    );
  }

  /// Hoja Cámara/Galería; la cámara pide permiso antes de abrirse (P1).
  Future<void> _selectCheckInPhoto() async {
    final source = await showPhotoSourceSheet(context);
    if (source == null || !mounted) return;

    if (source == ImageSource.camera) {
      final outcome = await requestPermissionInContext(
        context: context,
        rationale: PermissionRationales.camera,
        status: widget.cameraPermissionStatus ?? () => Permission.camera.status,
        request: widget.requestCameraPermission ?? Permission.camera.request,
      );
      if (!mounted) return;
      switch (outcome) {
        case PermissionOutcome.granted:
          break;
        case PermissionOutcome.dismissed:
          return;
        case PermissionOutcome.denied:
          _showSnack(
            'Permiso de cámara denegado. Puedes elegir una foto de la galería.',
          );
          return;
        case PermissionOutcome.permanentlyDenied:
          showAppSnackBar(
            context,
            message:
                'La cámara está desactivada para FitTrack360. Actívala en '
                'los ajustes del sistema o elige una foto de la galería.',
            variant: StatusBannerVariant.warning,
            actionLabel: 'Abrir ajustes',
            onAction: () => (widget.openSettings ?? openAppSettings)(),
            duration: const Duration(seconds: 8),
          );
          return;
      }
    }

    final XFile? picked;
    try {
      picked = await (widget.pickCheckInPhoto ?? _pickImage)(source);
    } on PlatformException {
      if (!mounted) return;
      _showSnack(
        source == ImageSource.camera
            ? 'No se pudo abrir la cámara. Intenta de nuevo.'
            : 'No se pudo abrir la galería. Intenta de nuevo.',
      );
      return;
    }
    if (picked == null || !mounted) return;
    _vm.selectPendingPhoto(File(picked.path), label: _photoLabel(source));
  }

  /// Pull-to-refresh (QA-11): si falla, los datos visibles se quedan y la
  /// vista avisa encima con `refreshError` (QA-12, H-03, como Comidas).
  Future<void> _refresh() => _vm.refreshMetrics();

  /// Texto del aviso «No se pudo actualizar» (glosario §4).
  String? get _refreshErrorMessage {
    final error = _vm.refreshError;
    if (error == null) return null;
    return describeProgressError(error);
  }

  /// Texto amigable para la foto elegida: el nombre que genera el selector
  /// (`image_picker_…`) no le dice nada al usuario.
  static String _photoLabel(ImageSource source) => source == ImageSource.camera
      ? 'Foto tomada con la cámara'
      : 'Foto elegida de la galería';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        return ProgressPage(
          initialRange: _vm.range,
          loadErrorMessage: _vm.loadErrorMessage,
          chartStatus: _vm.chartStatus,
          checkInStatus: _vm.checkInStatus,
          historyStatus: _vm.historyStatus,
          comparisonStatus: _vm.comparisonStatus,
          chartData: _vm.chartData,
          historyEntries: _vm.historyEntries,
          initialPhotoSlot: _vm.initialPhotoSlot,
          currentPhotoSlot: _vm.currentPhotoSlot,
          selectedCheckInPhotoLabel: _vm.selectedCheckInPhotoLabel,
          selectedCheckInPhotoFile: _vm.pendingPhotoFile,
          isSubmittingCheckIn: _vm.isSubmittingCheckIn,
          checkInFeedback: _vm.checkInFeedback,
          checkInFeedbackTone: _vm.checkInFeedbackTone,
          checkInSavedCount: _vm.checkInSavedCount,
          onBack: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/app');
            }
          },
          onRangeChanged: _vm.setRange,
          onSelectCheckInPhoto: _selectCheckInPhoto,
          onRemoveCheckInPhoto: _vm.clearPendingPhoto,
          onCheckInEdited: _vm.clearCheckInFeedback,
          // El resultado se muestra dentro del formulario (checkInFeedback).
          onSubmitCheckIn: (ProgressCheckInDraft draft) =>
              _vm.submitCheckIn(draft),
          // Con una sola foto se abre la vista de foto inicial (nunca una
          // pantalla vacía); sin fotos la tarjeta no muestra «Ver detalle».
          onComparePhotos: () => context.push(
            '/app/progreso/comparar',
            extra: _vm.sessionComparison ?? const PhotoComparison(),
          ),
          onAddPhoto: () => context.push('/app/foto'),
          onSendToContact: () =>
              context.push('/app/progreso/enviar', extra: _vm.shareMessage),
          onRetryChart: _vm.reloadMetrics,
          onRetryHistory: _vm.reloadMetrics,
          onRetryComparison: _vm.refreshComparison,
          onRefresh: _refresh,
          refreshErrorMessage: _refreshErrorMessage,
          onRetryConnection: _vm.reloadMetrics,
          connectivityService: widget.connectivityService,
          photoLoader: _photoLoader,
        );
      },
    );
  }
}
