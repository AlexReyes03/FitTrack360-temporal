import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/network/connectivity_service.dart';
import '../../../core/widgets/app_refresh_indicator.dart';
import '../../../core/widgets/offline_banner.dart';
import '../../../core/widgets/remote_state_views.dart';
import '../../../design_system/components/page_header.dart';
import '../../../design_system/components/secondary_button.dart';
import '../../../design_system/templates/app_scaffold_template.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../../design_system/tokens/app_typography.dart';
import '../../auth/data/auth_api.dart';
import '../../home/presentation/widgets/home_navigation_shell.dart';
import '../data/progress_photos_api.dart';
import 'state/progress_view_state.dart';
import 'widgets/progress_checkin_card.dart';
import 'widgets/progress_history_card.dart';
import 'widgets/progress_photo_comparison_card.dart';
import 'widgets/progress_range_selector.dart';
import 'widgets/progress_weight_chart_card.dart';

/// Vista 9: Progreso biométrico e historial (maquetación Liquid Glass).
///
/// Vista pura: recibe estado y callbacks (ver `ProgressShellPage`). Los datos
/// de maqueta solo se muestran con [usePreviewData] explícito (demos/tests).
class ProgressPage extends StatefulWidget {
  const ProgressPage({
    super.key,
    this.initialRange = ProgressRange.d30,
    this.loadErrorMessage = apiNetworkErrorMessage,
    this.chartStatus = ProgressSectionStatus.data,
    this.checkInStatus = ProgressSectionStatus.data,
    this.historyStatus = ProgressSectionStatus.data,
    this.comparisonStatus = ProgressSectionStatus.data,
    this.chartData,
    this.historyEntries,
    this.initialPhotoSlot,
    this.currentPhotoSlot,
    this.usePreviewData = false,
    this.selectedCheckInPhotoLabel,
    this.selectedCheckInPhotoFile,
    this.isSubmittingCheckIn = false,
    this.checkInFeedback,
    this.checkInFeedbackTone = ProgressFeedbackTone.success,
    this.checkInSavedCount = 0,
    this.onBack,
    this.onRangeChanged,
    this.onSelectCheckInPhoto,
    this.onRemoveCheckInPhoto,
    this.onSubmitCheckIn,
    this.onCheckInEdited,
    this.onComparePhotos,
    this.onAddPhoto,
    this.onSendToContact,
    this.onRetryChart,
    this.onRetryHistory,
    this.onRetryComparison,
    this.onRefresh,
    this.refreshErrorMessage,
    this.onRetryConnection,
    this.connectivityService,
    this.photoLoader,
  });

  final ProgressRange initialRange;
  final ProgressSectionStatus chartStatus;
  final ProgressSectionStatus checkInStatus;
  final ProgressSectionStatus historyStatus;
  final ProgressSectionStatus comparisonStatus;
  final ProgressChartData? chartData;
  final List<ProgressHistoryEntry>? historyEntries;
  final ProgressPhotoPreviewSlot? initialPhotoSlot;
  final ProgressPhotoPreviewSlot? currentPhotoSlot;

  /// Rellena gráfica, historial y fotos con datos de maqueta cuando no se
  /// pasan. Producción lo deja en `false`.
  final bool usePreviewData;
  final String? selectedCheckInPhotoLabel;
  final File? selectedCheckInPhotoFile;
  final bool isSubmittingCheckIn;
  final String? checkInFeedback;
  final ProgressFeedbackTone checkInFeedbackTone;

  /// Métricas guardadas en esta sesión; limpia el formulario al cambiar.
  final int checkInSavedCount;
  final VoidCallback? onBack;
  final ValueChanged<ProgressRange>? onRangeChanged;
  final VoidCallback? onSelectCheckInPhoto;
  final VoidCallback? onRemoveCheckInPhoto;
  final ValueChanged<ProgressCheckInDraft>? onSubmitCheckIn;

  /// El formulario cambió o falló su validación: se borra el aviso anterior.
  final VoidCallback? onCheckInEdited;
  final VoidCallback? onComparePhotos;
  final VoidCallback? onAddPhoto;

  /// «Enviar a un contacto» (O7). Sin él no se muestra el botón.
  final VoidCallback? onSendToContact;
  final VoidCallback? onRetryChart;
  final VoidCallback? onRetryHistory;
  final VoidCallback? onRetryComparison;

  /// Pull-to-refresh común (UX-03, QA-11). Sin él la lista no se jala.
  final RefreshCallback? onRefresh;

  /// Motivo del último pull-to-refresh fallido (QA-12, H-03). Los datos
  /// visibles se conservan y se avisa encima, como en Comidas; «Reintentar»
  /// vuelve a llamar a [onRefresh].
  final String? refreshErrorMessage;

  /// Texto de error de la gráfica y el historial cuando la carga falla, con
  /// el mismo mensaje del glosario que el resto de las pestañas (QA-16).
  final String loadErrorMessage;

  /// «Reintentar» del aviso sin conexión: vuelve a pedir los datos.
  final VoidCallback? onRetryConnection;

  /// Fuente de conectividad del aviso sin conexión; inyectable en pruebas.
  final ConnectivityService? connectivityService;

  /// Carga las miniaturas de la comparación; sin él se muestra un marcador.
  final ProgressPhotoLoader? photoLoader;

  @override
  State<ProgressPage> createState() => _ProgressPageState();
}

class _ProgressPageState extends State<ProgressPage> {
  late ProgressRange _selectedRange;

  static const ProgressChartData _emptyChart = ProgressChartData(
    currentWeightKg: 0,
    periodDeltaKg: 0,
    averageWeightKg: 0,
    points: [],
  );

  static const Map<ProgressRange, ProgressChartData> _previewChartByRange = {
    ProgressRange.d7: ProgressChartData(
      currentWeightKg: 74.2,
      periodDeltaKg: -0.4,
      averageWeightKg: 74.4,
      points: [
        ProgressChartPoint(label: 'Lun', weightKg: 74.6),
        ProgressChartPoint(label: 'Mié', weightKg: 74.5),
        ProgressChartPoint(label: 'Vie', weightKg: 74.3),
        ProgressChartPoint(label: 'Hoy', weightKg: 74.2),
      ],
    ),
    ProgressRange.d30: ProgressChartData(
      currentWeightKg: 74.2,
      periodDeltaKg: -1.4,
      averageWeightKg: 74.9,
      points: [
        ProgressChartPoint(label: 'Sem 1', weightKg: 75.6),
        ProgressChartPoint(label: 'Sem 2', weightKg: 75.1),
        ProgressChartPoint(label: 'Sem 3', weightKg: 74.6),
        ProgressChartPoint(label: 'Hoy', weightKg: 74.2),
      ],
    ),
    ProgressRange.d90: ProgressChartData(
      currentWeightKg: 74.2,
      periodDeltaKg: -3.2,
      averageWeightKg: 75.8,
      points: [
        ProgressChartPoint(label: 'Ene', weightKg: 77.4),
        ProgressChartPoint(label: 'Feb', weightKg: 76.1),
        ProgressChartPoint(label: 'Mar', weightKg: 74.9),
        ProgressChartPoint(label: 'Abr', weightKg: 74.2),
      ],
    ),
    ProgressRange.y1: ProgressChartData(
      currentWeightKg: 74.2,
      periodDeltaKg: -6.3,
      averageWeightKg: 77.1,
      points: [
        ProgressChartPoint(label: 'May', weightKg: 80.5),
        ProgressChartPoint(label: 'Ago', weightKg: 78.2),
        ProgressChartPoint(label: 'Nov', weightKg: 76.4),
        ProgressChartPoint(label: 'Feb', weightKg: 75.0),
        ProgressChartPoint(label: 'Hoy', weightKg: 74.2),
      ],
    ),
  };

  static const List<ProgressHistoryEntry> _previewHistory = [
    ProgressHistoryEntry(
      dateLabel: 'Hoy · 07:30',
      weightKg: 74.2,
      weeklyDiffKg: -0.4,
      note: 'En ayunas, buena recuperación',
    ),
    ProgressHistoryEntry(
      dateLabel: '12 abr',
      weightKg: 74.6,
      weeklyDiffKg: -0.5,
      note: 'Constante con hidratación y pasos',
    ),
    ProgressHistoryEntry(
      dateLabel: '05 abr',
      weightKg: 75.1,
      weeklyDiffKg: -0.5,
      note: 'Semana de descarga en fuerza',
    ),
    ProgressHistoryEntry(
      dateLabel: '29 mar',
      weightKg: 75.6,
      weeklyDiffKg: null,
      note: 'Registro base del mes',
    ),
  ];

  static const ProgressPhotoPreviewSlot _previewInitialPhoto =
      ProgressPhotoPreviewSlot(
        label: 'Inicial',
        dateLabel: '10 ene 2026',
        weightLabel: '77.4 kg',
        caption: 'Frente · Inicio',
      );

  static const ProgressPhotoPreviewSlot _previewCurrentPhoto =
      ProgressPhotoPreviewSlot(
        label: 'Actual',
        dateLabel: '19 abr 2026',
        weightLabel: '74.2 kg',
        caption: 'Frente · Reciente',
      );

  @override
  void initState() {
    super.initState();
    _selectedRange = widget.initialRange;
  }

  @override
  void didUpdateWidget(covariant ProgressPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialRange != oldWidget.initialRange &&
        widget.initialRange != _selectedRange) {
      _selectedRange = widget.initialRange;
    }
  }

  void _handleRangeSelected(ProgressRange range) {
    if (_selectedRange == range) return;
    setState(() => _selectedRange = range);
    widget.onRangeChanged?.call(range);
  }

  @override
  Widget build(BuildContext context) {
    final preview = widget.usePreviewData;
    final chartData =
        widget.chartData ??
        (preview ? _previewChartByRange[_selectedRange]! : _emptyChart);
    final historyEntries =
        widget.historyEntries ??
        (preview ? _previewHistory : const <ProgressHistoryEntry>[]);
    final initialPhoto =
        widget.initialPhotoSlot ?? (preview ? _previewInitialPhoto : null);
    final currentPhoto =
        widget.currentPhotoSlot ?? (preview ? _previewCurrentPhoto : null);

    final embedded = HomeNavigationShell.isEmbedded(context);
    final showBack =
        widget.onBack != null &&
        (!embedded || HomeNavigationShell.canGoBack(context));
    final content = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSpacing.contentMaxWidth),
        child: ListView(
          // Jalable aunque el contenido sea corto (pull-to-refresh).
          physics: widget.onRefresh == null
              ? null
              : const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            AppSpacing.md,
            embedded ? AppSpacing.sm : AppSpacing.md,
            AppSpacing.md,
            AppSpacing.lg,
          ),
          children: [
            PageHeader(
              title: 'Progreso',
              subtitle: 'Evolución biométrica e historial',
              showBack: showBack,
              onBack: widget.onBack,
            ),
            const SizedBox(height: AppSpacing.base),
            if (widget.refreshErrorMessage case final message?) ...[
              RemoteErrorView(
                key: const Key('progress-refresh-error'),
                compact: true,
                icon: Icons.cloud_off_rounded,
                title: 'No se pudo actualizar',
                message: message,
                onRetry: widget.onRefresh,
              ),
              const SizedBox(height: AppSpacing.sectionGap),
            ],
            ProgressRangeSelector(
              selected: _selectedRange,
              onSelected: _handleRangeSelected,
            ),
            const SizedBox(height: AppSpacing.sectionGap),
            ProgressWeightChartCard(
              range: _selectedRange,
              status: widget.chartStatus,
              data: chartData,
              onRetry: widget.onRetryChart,
              errorMessage: widget.loadErrorMessage,
            ),
            if (widget.onSendToContact case final onSend?) ...[
              const SizedBox(height: AppSpacing.sm),
              SecondaryButton(
                key: const Key('progress-send-to-contact'),
                label: 'Enviar a un contacto',
                icon: Icons.send_outlined,
                expand: true,
                onPressed: onSend,
              ),
            ],
            const SizedBox(height: AppSpacing.sectionGap),
            ProgressCheckInCard(
              units: chartData.units,
              status: widget.checkInStatus,
              selectedPhotoLabel: widget.selectedCheckInPhotoLabel,
              selectedPhotoFile: widget.selectedCheckInPhotoFile,
              isSubmitting: widget.isSubmittingCheckIn,
              feedbackMessage: widget.checkInFeedback,
              feedbackTone: widget.checkInFeedbackTone,
              savedCount: widget.checkInSavedCount,
              onSelectPhoto: widget.onSelectCheckInPhoto,
              onRemovePhoto: widget.onRemoveCheckInPhoto,
              onSubmit: widget.onSubmitCheckIn,
              onEdited: widget.onCheckInEdited,
            ),
            const SizedBox(height: AppSpacing.sectionGap),
            ProgressHistoryCard(
              status: widget.historyStatus,
              entries: historyEntries,
              onRetry: widget.onRetryHistory,
              errorMessage: widget.loadErrorMessage,
            ),
            const SizedBox(height: AppSpacing.sectionGap),
            ProgressPhotoComparisonCard(
              status: widget.comparisonStatus,
              initialSlot: initialPhoto,
              currentSlot: currentPhoto,
              onCompareFullScreen: widget.onComparePhotos,
              onAddPhoto: widget.onAddPhoto,
              onRetry: widget.onRetryComparison,
              photoLoader: widget.photoLoader,
            ),
            const SizedBox(height: AppSpacing.md),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
              child: Text(
                'Seguimiento personal orientativo. No sustituye valoración ni diagnóstico médico.',
                textAlign: TextAlign.center,
                style: AppTypography.meta.copyWith(
                  fontWeight: FontWeight.w500,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    final onRefresh = widget.onRefresh;
    final list = onRefresh == null
        ? content
        : AppRefreshIndicator(onRefresh: onRefresh, child: content);
    // El aviso sin conexión queda fijo arriba; los datos visibles se
    // conservan y «Reintentar» vuelve a pedirlos (UX-03, #223).
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OfflineBanner(
          service: widget.connectivityService,
          onRetry: () => widget.onRetryConnection?.call(),
        ),
        Expanded(child: list),
      ],
    );
    if (embedded) {
      return Scaffold(backgroundColor: Colors.transparent, body: body);
    }
    return AppScaffoldTemplate(body: SafeArea(child: body));
  }
}
