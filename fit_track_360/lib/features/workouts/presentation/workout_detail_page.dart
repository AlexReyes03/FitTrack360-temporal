import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/async_state.dart';
import '../../../core/contacts/contact_messaging.dart';
import '../../../core/contacts/send_to_contact.dart';
import 'workout_share_text.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/units/units_preference.dart';
import '../../../core/widgets/offline_banner.dart';
import '../../../core/widgets/remote_state_views.dart';
import '../../../design_system/components/glass_dialog.dart';
import '../../../design_system/components/glass_surface.dart';
import '../../../design_system/components/page_header.dart';
import '../../../design_system/components/primary_button.dart';
import '../../../design_system/components/secondary_button.dart';
import '../../../design_system/templates/app_scaffold_template.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../../design_system/tokens/app_typography.dart';
import '../../auth/data/auth_api.dart';
import '../data/workouts_api.dart';
import '../data/workout_session.dart';
import 'tracker_session_page.dart';
import 'workout_form_page.dart';
import '../data/workouts_repository_impl.dart';
import '../domain/workout_summary.dart';
import '../domain/workout_summary_sharer.dart';
import '../domain/workouts_repository.dart';
import 'workout_detail_format.dart';
import 'workout_detail_view_model.dart';
import '../../exercises/presentation/exercise_display_name.dart';

/// Detalle de una sesión (W11-10): resumen, ejercicios, notas y comparación
/// con la sesión anterior.
class WorkoutDetailPage extends StatefulWidget {
  const WorkoutDetailPage({
    super.key,
    required this.sessionId,
    this.repository,
    this.sharer,
    this.api,
    this.connectivityService,
    this.contactPicker,
    this.messageLauncher,
  });

  final String sessionId;
  final WorkoutsRepository? repository;
  final WorkoutSummarySharer? sharer;
  final WorkoutsApi? api;

  /// Fuente del banner «Sin conexión»; por defecto [ConnectivityService].
  final ConnectivityService? connectivityService;

  /// O7: selector de contactos y app de mensajes; inyectables en pruebas.
  final ContactPicker? contactPicker;
  final MessageLauncher? messageLauncher;

  @override
  State<WorkoutDetailPage> createState() => _WorkoutDetailPageState();
}

class _WorkoutDetailPageState extends State<WorkoutDetailPage> {
  ApiClient? _client;
  final _shareKey = GlobalKey();
  late final WorkoutDetailViewModel _viewModel;

  /// Redibuja con el ViewModel y con cada cambio kg↔lb de Perfil (UX-14):
  /// el detalle puede quedar abierto en la pestaña mientras se cambia.
  late final Listenable _redraw;
  bool _repeating = false;
  late final WorkoutsApi _api =
      widget.api ?? WorkoutsApi(_client ??= ApiClient());
  late final ConnectivityService _connectivity =
      widget.connectivityService ?? ConnectivityService();
  StreamSubscription<bool>? _connectivitySubscription;

  Future<void> _editSession() async {
    final session = _viewModel.session;
    if (session == null) return;
    final changed = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(
        builder: (_) => WorkoutFormPage(
          api: _api,
          editingSession: session,
          profileClient: _client,
          connectivityService: _connectivity,
        ),
      ),
    );
    if (changed == true && mounted) await _viewModel.load();
  }

  Future<void> _deleteSession() async {
    final confirm = await showGlassConfirmDialog(
      context: context,
      title: '¿Eliminar esta sesión?',
      message: 'Se eliminarán sus series y notas. No se puede deshacer.',
      confirmLabel: 'Eliminar',
      destructive: true,
    );
    if (!confirm || !mounted) return;
    final deleted = await _viewModel.deleteSession();
    if (deleted && mounted) _goBack();
  }

  @override
  void initState() {
    super.initState();
    final repository =
        widget.repository ??
        ApiWorkoutsRepository(WorkoutsApi(_client = ApiClient()));
    _viewModel = WorkoutDetailViewModel(
      repository: repository,
      sessionId: widget.sessionId,
      sharer: widget.sharer,
    )..addListener(_onSessionExpired);
    _redraw = Listenable.merge([_viewModel, appUnitsPreference]);
    _connectivitySubscription = _connectivity.onStatusChange.listen(
      _onConnectivityChange,
      onError: (_) {}, // Un fallo del plugin no debe tumbar la pantalla.
    );
    _viewModel.load();
  }

  /// Al recuperar la red, recarga solo si la última carga falló.
  void _onConnectivityChange(bool online) {
    if (online && mounted && _viewModel.summary is AsyncError) {
      _viewModel.load();
    }
  }

  /// «Reintentar» del banner: recarga si no hay una sesión en pantalla.
  void _retryAfterOffline() {
    if (_viewModel.summary is! AsyncData) unawaited(_viewModel.load());
  }

  void _onSessionExpired() {
    if (_viewModel.sessionExpired && mounted) context.go('/login');
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    _viewModel
      ..removeListener(_onSessionExpired)
      ..dispose();
    _client?.dispose();
    super.dispose();
  }

  /// Vuelve a la pantalla anterior; si se abrió por enlace directo y no hay
  /// historial, va al listado de entrenamientos.
  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/app/entrenamientos');
    }
  }

  Rect? _shareOrigin() {
    final box = _shareKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _shareSummary() =>
      _viewModel.shareSummary(origin: _shareOrigin());

  /// O7: el mismo resumen que «Compartir», enviado a un contacto por
  /// WhatsApp o SMS. Si no hay selector, se escribe el número a mano.
  Future<void> _sendToContact() async {
    final summary = _viewModel.summary.dataOrNull;
    if (summary == null) return;
    await sendTextToContact(
      context,
      text: buildWorkoutShareText(summary),
      picker: widget.contactPicker ?? SystemContactPicker(),
      launcher: widget.messageLauncher ?? UrlMessageLauncher(),
    );
  }

  Future<void> _repeatSession() async {
    if (_repeating) return;
    final draft = _viewModel.repeatDraft();
    if (draft == null) return;

    setState(() => _repeating = true);
    await context.push(
      workoutTrackerRoute,
      extra: TrackerSessionArgs(draft: draft),
    );
    if (mounted) setState(() => _repeating = false);
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffoldTemplate(
      // Cabecera común (UX-02, #284): sin historial vuelve al listado.
      header: PageHeader(title: 'Sesión', onBack: _goBack),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OfflineBanner(service: _connectivity, onRetry: _retryAfterOffline),
            Expanded(
              child: ListenableBuilder(
                listenable: _redraw,
                builder: (context, _) {
                  if (_viewModel.notFound) {
                    return _StateScroll(
                      child: RemoteEmptyView(
                        title: workoutNotFoundMessage,
                        message: 'Puede que se haya eliminado.',
                        icon: Icons.search_off_rounded,
                        actionLabel: 'Volver al listado',
                        onAction: () => context.go('/app/entrenamientos'),
                      ),
                    );
                  }
                  // Estados remotos con las vistas comunes del DS (UX-03).
                  return _viewModel.summary.when(
                    loading: () => const _StateScroll(
                      child: RemoteLoadingView(message: 'Cargando sesión…'),
                    ),
                    data: (summary) => _DetailContent(
                      summary: summary,
                      session: _viewModel.session!,
                      deleting: _viewModel.deleting,
                      onEdit: _editSession,
                      onDelete: _deleteSession,
                      comparison: _viewModel.comparison,
                      actionError: _viewModel.actionError,
                      sharing: _viewModel.sharing,
                      repeating: _repeating,
                      shareKey: _shareKey,
                      onShare: _shareSummary,
                      onSendToContact: _sendToContact,
                      onRepeat: _repeatSession,
                    ),
                    error: (error, _) => _StateScroll(
                      child: RemoteErrorView(
                        message: error is AuthApiException
                            ? error.message
                            : 'No se pudo conectar',
                        onRetry: _viewModel.load,
                      ),
                    ),
                    empty: () => _StateScroll(
                      child: RemoteErrorView(
                        message: 'No hay datos de esta sesión',
                        onRetry: _viewModel.load,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Contenedor desplazable de los estados de carga, error y no disponible.
class _StateScroll extends StatelessWidget {
  const _StateScroll({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: child,
    );
  }
}

class _DetailContent extends StatelessWidget {
  const _DetailContent({
    required this.summary,
    required this.session,
    required this.deleting,
    required this.onEdit,
    required this.onDelete,
    required this.comparison,
    required this.actionError,
    required this.sharing,
    required this.repeating,
    required this.shareKey,
    required this.onShare,
    required this.onSendToContact,
    required this.onRepeat,
  });

  final WorkoutSummary summary;
  final WorkoutSession session;
  final bool deleting;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final AsyncState<WorkoutComparison> comparison;
  final String? actionError;
  final bool sharing;
  final bool repeating;
  final GlobalKey shareKey;
  final VoidCallback onShare;
  final VoidCallback onSendToContact;
  final VoidCallback onRepeat;

  @override
  Widget build(BuildContext context) {
    final notes = summary.notes;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            formatDateTime(summary.startedAt),
            style: AppTypography.body.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.md),
          PrimaryButton(
            label: 'Repetir entrenamiento',
            onPressed: repeating || deleting ? null : onRepeat,
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: SecondaryButton(
                  label: 'Editar',
                  icon: Icons.edit_outlined,
                  expand: true,
                  onPressed: deleting ? null : onEdit,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: SecondaryButton(
                  key: shareKey,
                  label: sharing ? 'Compartiendo…' : 'Compartir',
                  icon: Icons.ios_share_rounded,
                  expand: true,
                  isLoading: sharing,
                  onPressed: onShare,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          SecondaryButton(
            key: const Key('workout-send-contact'),
            label: 'Enviar a un contacto',
            icon: Icons.send_outlined,
            expand: true,
            onPressed: deleting ? null : onSendToContact,
          ),
          const SizedBox(height: AppSpacing.xs),
          SecondaryButton(
            label: deleting ? 'Eliminando…' : 'Eliminar sesión',
            icon: Icons.delete_outline_rounded,
            variant: SecondaryButtonVariant.destructive,
            expand: true,
            isLoading: deleting,
            onPressed: onDelete,
          ),
          if (actionError != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              actionError!,
              style: AppTypography.body.copyWith(color: AppColors.dangerText),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          GlassSurface(
            child: Row(
              children: [
                _Metric(
                  label: 'Duración',
                  value: formatDuration(summary.duration),
                ),
                _Metric(label: 'Volumen', value: formatVolume(summary)),
                _Metric(label: 'Series', value: '${summary.setCount}'),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          _Section(
            title: 'Ejercicios',
            children: summary.exercises.isEmpty
                ? [const _Muted('Sin ejercicios registrados')]
                : [
                    for (final exercise in summary.exercises)
                      Text(
                        '${exerciseDisplayName(exercise)} · '
                        '${formatSetCount(summary.setsPerExercise[exercise]!)}',
                        style: AppTypography.body,
                      ),
                    for (final set in session.sets)
                      Text(
                        '${exerciseDisplayName(set.exerciseName)}: ${set.reps} reps, ${formatKg(set.weightKg ?? 0)}',
                        style: AppTypography.body,
                      ),
                  ],
          ),
          const SizedBox(height: AppSpacing.md),
          _Section(
            title: 'Notas',
            children: [
              if (notes == null || notes.trim().isEmpty)
                const _Muted('Sin notas')
              else
                Text(notes, style: AppTypography.body),
            ],
          ),
          if (summary.location case final location?) ...[
            const SizedBox(height: AppSpacing.md),
            _Section(
              title: 'Ubicación',
              children: [Text(location, style: AppTypography.body)],
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          _ComparisonSection(state: comparison),
        ],
      ),
    );
  }
}

class _ComparisonSection extends StatelessWidget {
  const _ComparisonSection({required this.state});

  final AsyncState<WorkoutComparison> state;

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: 'Comparación con la sesión anterior',
      children: [
        state.when(
          loading: () => const _Muted('Cargando comparación…'),
          data: (comparison) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Muted(
                'Anterior: ${formatDateTime(comparison.previousStartedAt)}',
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  _Metric(
                    label: 'Duración',
                    value: formatDurationDelta(comparison.durationDelta),
                  ),
                  _Metric(
                    label: 'Volumen',
                    value: formatVolumeDelta(comparison),
                  ),
                  _Metric(
                    label: 'Series',
                    value: formatIntDelta(comparison.setCountDelta),
                  ),
                ],
              ),
            ],
          ),
          error: (_, _) => const _Muted('No se pudo cargar la comparación.'),
          empty: () =>
              const _Muted('Aún no hay una sesión anterior para comparar.'),
        ),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTypography.body.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(value, style: AppTypography.sectionTitle),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: AppTypography.sectionTitle),
          ),
          const SizedBox(height: AppSpacing.xs),
          ...children,
        ],
      ),
    );
  }
}

class _Muted extends StatelessWidget {
  const _Muted(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppTypography.body.copyWith(color: AppColors.textSecondary),
    );
  }
}
