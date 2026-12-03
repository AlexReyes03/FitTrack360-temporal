import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/async_state.dart';
import '../../../core/format/app_format.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/widgets/app_refresh_indicator.dart';
import '../../../core/widgets/offline_banner.dart';
import '../../../core/widgets/remote_state_views.dart';
import '../../../design_system/components/app_snack_bar.dart';
import '../../../design_system/components/glass_surface.dart';
import '../../../design_system/components/primary_button.dart';
import '../../../design_system/components/secondary_button.dart';
import '../../../design_system/components/status_banner.dart';
import '../../../design_system/templates/app_scaffold_template.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_radii.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../../design_system/tokens/app_typography.dart';
import '../../auth/data/auth_api.dart';
import '../../exercises/data/exercises_api.dart';
import '../../home/presentation/widgets/home_navigation_shell.dart';
import '../data/workout_session.dart';
import '../data/workouts_api.dart';
import '../data/workouts_repository_impl.dart';
import '../domain/workout_session_draft.dart';
import 'tracker_session_page.dart';
import 'workout_detail_format.dart';
import 'workout_form_page.dart';
import 'workout_history_view_model.dart';
import 'widgets/tracker_controls.dart';
import '../../../design_system/components/page_header.dart';

/// Ruta del listado de rutinas (plantillas para «Iniciar entrenamiento»).
const routinesRoute = '/app/rutinas';

/// Ruta de esta pestaña; al volver a ella se recarga el historial.
const workoutsRoute = '/app/entrenamientos';

/// Pestaña Entrenamientos: acciones para entrenar e historial en tarjetas.
///
/// Flujo único: rutina o borrador → tracker («Iniciar entrenamiento»). El formulario
/// ([WorkoutFormPage]) es solo para «Registrar entrenamiento pasado».
class WorkoutsPage extends StatefulWidget {
  const WorkoutsPage({
    super.key,
    this.api,
    this.draft,
    this.profileClient,
    this.apiClientFactory = ApiClient.new,
    this.connectivityService,
    this.exercisesApi,
  });

  final WorkoutsApi? api;

  /// Catálogo para el selector de ejercicios del registro pasado; opcional.
  final ExercisesApi? exercisesApi;
  final ApiClient? profileClient;

  /// Crea el cliente HTTP propio solo cuando no se inyecta [api].
  final ApiClient Function() apiClientFactory;

  /// Borrador recibido por la ruta (enlaces anteriores a #228): se abre en el
  /// tracker, que es el único flujo para entrenar.
  final WorkoutSessionDraft? draft;
  final ConnectivityService? connectivityService;

  @override
  State<WorkoutsPage> createState() => _WorkoutsPageState();
}

class _WorkoutsPageState extends State<WorkoutsPage> {
  ApiClient? _ownClient;
  late final WorkoutsApi _api =
      widget.api ?? WorkoutsApi(_ownClient = widget.apiClientFactory());
  late final ConnectivityService _connectivity =
      widget.connectivityService ?? ConnectivityService();
  StreamSubscription<bool>? _connectivitySubscription;
  late final WorkoutHistoryViewModel _history = WorkoutHistoryViewModel(
    ApiWorkoutsRepository(_api),
  )..addListener(_onHistoryChanged);
  GoRouter? _router;
  String? _lastPath;

  @override
  void initState() {
    super.initState();
    _connectivitySubscription = _connectivity.onStatusChange.listen(
      _onConnectivityChange,
      onError: (_) {}, // Un fallo del plugin no debe tumbar la pantalla.
    );
    _load();
    if (widget.draft case final draft?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startTracker(TrackerSessionArgs(draft: draft));
      });
    }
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

  @override
  void dispose() {
    _router?.routerDelegate.removeListener(_onRouteChanged);
    _connectivitySubscription?.cancel();
    _history
      ..removeListener(_onHistoryChanged)
      ..dispose();
    _ownClient?.dispose();
    super.dispose();
  }

  /// Ruta visible en primer plano, incluidas las abiertas con `push`.
  String? _currentPath() {
    final delegate = _router?.routerDelegate;
    if (delegate == null || delegate.currentConfiguration.isEmpty) return null;
    return delegate.state.uri.path;
  }

  /// Al volver a esta pestaña (p. ej. tras finalizar en el tracker o borrar
  /// una sesión en su detalle) recarga el historial.
  void _onRouteChanged() {
    final path = _currentPath();
    final previous = _lastPath;
    _lastPath = path;
    if (path == workoutsRoute && previous != workoutsRoute && mounted) {
      _reload();
    }
  }

  Future<void> _load() => _history.load();

  /// QA-12 (H-03): recarga conservando el historial visible; si falla, se
  /// avisa encima de la lista (como Comidas). Sin nada cargado equivale a
  /// [_load].
  Future<void> _reload() => _history.refresh();

  void _onHistoryChanged() {
    if (!mounted) return;
    if (_history.sessionExpired) {
      context.go('/login');
      return;
    }
    setState(() {});
  }

  /// Al recuperar la red, recarga solo si la última carga falló.
  void _onConnectivityChange(bool online) {
    if (online && mounted && _history.state is AsyncError) _load();
  }

  /// Carga incremental: cerca del final de la lista pide la página siguiente.
  bool _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis == Axis.vertical &&
        notification.metrics.extentAfter < _loadMoreThreshold &&
        _history.loadMoreError == null) {
      _history.loadMore();
    }
    return false;
  }

  static const double _loadMoreThreshold = 320;

  /// Al volver, [_onRouteChanged] recarga el historial.
  void _startTracker([TrackerSessionArgs? args]) {
    context.push(workoutTrackerRoute, extra: args);
  }

  Future<void> _registerPast() async {
    final saved = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(
        builder: (_) => WorkoutFormPage(
          api: _api,
          profileClient: _ownClient ?? widget.profileClient,
          exercisesApi: widget.exercisesApi,
          connectivityService: _connectivity,
        ),
      ),
    );
    if (saved != true || !mounted) return;
    showAppSnackBar(
      context,
      message: 'Entrenamiento registrado',
      variant: StatusBannerVariant.success,
    );
    await _reload();
  }

  void _openSession(WorkoutSession session) {
    context.push('$workoutsRoute/${session.id}');
  }

  @override
  Widget build(BuildContext context) {
    final embedded = HomeNavigationShell.isEmbedded(context);
    final list = ListView(
      key: const Key('workouts-scroll'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        embedded ? AppSpacing.sm : AppSpacing.md,
        AppSpacing.md,
        AppSpacing.lg,
      ),
      children: [
        OfflineBanner(service: _connectivity, onRetry: _reload),
        // Cabecera con la anatomía de PageHeader (UX-02). «Ver rutinas» va
        // debajo del CTA y no junto al título: así «Entrenamientos» cabe en
        // 360 dp y con texto grande sin reducirse de más.
        PageHeader(
          title: 'Entrenamientos',
          singleLineTitle: true,
          // Como pestaña raíz del shell no hay a dónde regresar.
          showBack: HomeNavigationShell.canGoBack(context),
          onBack: () => Navigator.of(context).maybePop(),
        ),
        const SizedBox(height: AppSpacing.md),
        PrimaryButton(label: 'Iniciar entrenamiento', onPressed: _startTracker),
        const SizedBox(height: AppSpacing.xs),
        SecondaryButton(
          label: 'Ver rutinas',
          icon: Icons.list_alt_rounded,
          expand: true,
          onPressed: () => context.push(routinesRoute),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Elige un ejercicio o una de tus rutinas y registra tus series en '
          'vivo.',
          style: AppTypography.caption,
        ),
        const SizedBox(height: AppSpacing.lg),
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text('Historial', style: AppTypography.sectionTitle),
              ),
            ),
            SecondaryButton(
              label: 'Nuevo',
              semanticLabel: 'Registrar entrenamiento pasado',
              icon: Icons.add_rounded,
              size: SecondaryButtonSize.compact,
              onPressed: _registerPast,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          '¿Entrenaste sin la app? Usa «Nuevo» para registrarlo.',
          style: AppTypography.caption,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (_history.refreshError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: RemoteErrorView(
              compact: true,
              icon: Icons.cloud_off_rounded,
              title: 'No se pudo actualizar',
              message: _history.refreshError!,
              onRetry: _history.refresh,
            ),
          ),
        if (_history.state case AsyncData(:final data)) ...[
          for (final session in data)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: WorkoutHistoryCard(
                session: session,
                onTap: () => _openSession(session),
              ),
            ),
          _HistoryFooter(viewModel: _history),
        ] else
          AsyncStateView<List<WorkoutSession>>(
            state: _history.state,
            onRetry: _load,
            loadingMessage: 'Cargando sesiones…',
            emptyTitle: 'Aún no tienes sesiones',
            emptyMessage:
                'Entrena ahora o registra un entrenamiento pasado para empezar '
                'tu historial.',
            errorBuilder: (error, _) => RemoteErrorView(
              title: 'No se pudo cargar',
              message: error is AuthApiException
                  ? error.message
                  : apiNetworkErrorMessage,
              onRetry: _load,
            ),
            dataBuilder: (_) => const SizedBox.shrink(),
          ),
      ],
    );
    final content = AppRefreshIndicator(
      onRefresh: _history.refresh,
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: list,
      ),
    );
    if (embedded) {
      return Scaffold(backgroundColor: Colors.transparent, body: content);
    }
    return AppScaffoldTemplate(body: SafeArea(child: content));
  }
}

/// Pie del historial: «Cargar más», su estado de carga o el error de la
/// página siguiente (la lista ya cargada se conserva).
class _HistoryFooter extends StatelessWidget {
  const _HistoryFooter({required this.viewModel});

  final WorkoutHistoryViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final error = viewModel.loadMoreError;
    if (error != null) {
      return RemoteErrorView(
        key: const Key('workouts-load-more-error'),
        compact: true,
        title: 'No se pudieron cargar más sesiones',
        message: error,
        onRetry: viewModel.loadMore,
      );
    }
    if (!viewModel.hasMore) return const SizedBox(height: AppSpacing.xs);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: SecondaryButton(
        key: const Key('workouts-load-more'),
        label: 'Cargar más',
        expand: true,
        isLoading: viewModel.loadingMore,
        semanticLabel: viewModel.loadingMore
            ? 'Cargando más sesiones'
            : 'Cargar más sesiones',
        onPressed: viewModel.loadMore,
      ),
    );
  }
}

/// Tarjeta glass de una sesión del historial.
class WorkoutHistoryCard extends StatelessWidget {
  const WorkoutHistoryCard({
    super.key,
    required this.session,
    required this.onTap,
    this.now,
  });

  final WorkoutSession session;
  final VoidCallback onTap;

  /// Reloj para la fecha relativa; null usa la hora actual (pruebas).
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final ended = session.endedAt;
    final duration = ended == null
        ? null
        : formatDuration(ended.difference(session.startedAt));
    final exercises = {
      for (final set in session.sets) set.exerciseId ?? set.exerciseName,
    }.length;
    final summary = [
      if (exercises > 0)
        exercises == 1 ? '1 ejercicio' : '$exercises ejercicios',
      formatSetCount(session.sets.length),
    ].join(' · ');
    final notes = session.notes?.trim();
    final hasNotes = notes != null && notes.isNotEmpty;
    final when = AppFormat.relativeDateTime(session.startedAt, now: now);

    // La tarjeta entera abre el detalle: un solo botón con su resumen. Sin
    // excluir a los hijos, VoiceOver leía la fecha, el resumen y las notas
    // como textos sueltos y no como botón (H-19a de QA7).
    return Semantics(
      container: true,
      button: true,
      label: [
        'Sesión',
        when,
        if (duration != null) 'duración $duration',
        summary,
        hasNotes ? notes : 'sin notas',
      ].join(', ').replaceAll(' · ', ', '),
      excludeSemantics: true,
      onTap: onTap,
      child: GlassSurface(
        padding: EdgeInsets.zero,
        radius: AppRadii.inner,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadii.inner),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                // Mismo formato relativo que Inicio (QA-07).
                                when,
                                style: AppTypography.cardTitle,
                              ),
                            ),
                            if (duration != null)
                              TrackerTagChip(label: duration),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xxs),
                        Text(summary, style: AppTypography.caption),
                        const SizedBox(height: AppSpacing.xxs),
                        Text(
                          hasNotes ? notes : 'Sin notas',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.body.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
