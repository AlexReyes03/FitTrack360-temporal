import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/async_state.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/widgets/app_refresh_indicator.dart';
import '../../../core/widgets/offline_banner.dart';
import '../../../core/widgets/remote_state_views.dart';
import '../../../design_system/components/page_header.dart';
import '../../../design_system/templates/app_scaffold_template.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../../design_system/tokens/app_typography.dart';
import '../../auth/data/auth_api.dart';
import '../data/routines_api.dart';
import '../data/routines_reader.dart';
import 'start_session_button.dart';
import 'widgets/routine_exercise_tile.dart';

class RoutineDetailPage extends StatefulWidget {
  const RoutineDetailPage({
    super.key,
    required this.routineId,
    this.reader,
    this.connectivityService,
  });

  final String routineId;
  final RoutinesReader? reader;

  /// Fuente del banner «Sin conexión»; por defecto [ConnectivityService].
  final ConnectivityService? connectivityService;

  @override
  State<RoutineDetailPage> createState() => _RoutineDetailPageState();
}

class _RoutineDetailPageState extends State<RoutineDetailPage> {
  // El cliente solo se crea (y se libera) si la página no recibió un reader.
  late final ApiClient? _ownedClient = widget.reader == null
      ? ApiClient()
      : null;
  late final RoutinesReader _reader =
      widget.reader ?? RoutinesApi(_ownedClient!);
  late final ConnectivityService _connectivity =
      widget.connectivityService ?? ConnectivityService();
  StreamSubscription<bool>? _connectivitySubscription;

  AsyncState<RoutineDetail> _state = const AsyncLoading();

  /// Error de la última recarga con la rutina en pantalla (UX-03).
  Object? _refreshError;

  /// Descarta respuestas viejas cuando cambia la rutina solicitada.
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _connectivitySubscription = _connectivity.onStatusChange.listen(
      _onConnectivityChange,
      onError: (_) {}, // Un fallo del plugin no debe tumbar la pantalla.
    );
    _load();
  }

  /// Al recuperar la red, recarga solo si la última carga falló.
  void _onConnectivityChange(bool online) {
    if (online && mounted && _state is AsyncError) _load();
  }

  @override
  void didUpdateWidget(covariant RoutineDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.routineId != widget.routineId) {
      _load();
    }
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    _ownedClient?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final requestId = ++_requestId;
    setState(() {
      _state = const AsyncLoading();
      _refreshError = null;
    });
    try {
      final routine = await _reader.getById(widget.routineId);
      if (!mounted || requestId != _requestId) return;
      setState(() => _state = AsyncData(routine));
    } on SessionExpiredException {
      if (mounted) context.go('/login');
    } catch (error, stackTrace) {
      if (!mounted || requestId != _requestId) return;
      setState(() => _state = AsyncError(error, stackTrace));
    }
  }

  /// Pull-to-refresh: con la rutina en pantalla recarga sin pasar por
  /// «cargando» y, si falla, la conserva y muestra el error encima.
  Future<void> _refresh() async {
    if (_state is! AsyncData<RoutineDetail>) return _load();
    final requestId = ++_requestId;
    try {
      final routine = await _reader.getById(widget.routineId);
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _state = AsyncData(routine);
        _refreshError = null;
      });
    } on SessionExpiredException {
      if (mounted) context.go('/login');
    } catch (error) {
      if (!mounted || requestId != _requestId) return;
      setState(() => _refreshError = error);
    }
  }

  String _message(Object error) {
    if (error is RoutineNotFoundException) return error.toString();
    if (error is AuthApiException) return error.message;
    return apiNetworkErrorMessage;
  }

  @override
  Widget build(BuildContext context) {
    final routine = _state.dataOrNull;
    final refreshError = _refreshError;
    return AppScaffoldTemplate(
      // Cabecera común de subpantallas (UX-02, #284): el nombre de la rutina
      // es el título; sin historial vuelve al listado.
      header: PageHeader(
        title: routine == null
            ? 'Rutina'
            : routine.name.isEmpty
            ? 'Rutina sin nombre'
            : routine.name,
        // QA-16 (N-05): el nombre (hasta 120 caracteres) solo se ve aquí;
        // se muestra completo en los renglones que necesite, sin «…».
        wrapTitle: true,
        onBackFallback: () => context.go('/app/rutinas'),
      ),
      body: SafeArea(
        child: AppRefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.md,
              AppSpacing.lg,
            ),
            children: [
              OfflineBanner(
                service: _connectivity,
                onRetry: () => unawaited(_refresh()),
              ),
              const SizedBox(height: AppSpacing.xs),
              if (refreshError != null) ...[
                RemoteErrorView(
                  key: const Key('routine-refresh-error'),
                  compact: true,
                  title: 'No se pudo actualizar',
                  message: _message(refreshError),
                  onRetry: _refresh,
                ),
                const SizedBox(height: AppSpacing.sectionGap),
              ],
              // Estados remotos con las vistas comunes del DS (UX-03, #223).
              _state.when(
                loading: () =>
                    const RemoteLoadingView(message: 'Cargando rutina…'),
                data: _content,
                error: (error, _) =>
                    RemoteErrorView(message: _message(error), onRetry: _load),
                empty: () => const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _content(RoutineDetail routine) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (routine.notes != null) ...[
          Text(
            routine.notes!,
            style: AppTypography.body.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        StartSessionButton(routine: routine.toRoutine()),
        const SizedBox(height: AppSpacing.md),
        Semantics(
          header: true,
          child: Text(
            'Ejercicios (${routine.exercises.length})',
            style: AppTypography.sectionTitle,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (routine.exercises.isEmpty)
          Text(
            'Esta rutina no tiene ejercicios.',
            style: AppTypography.body.copyWith(color: AppColors.textSecondary),
          )
        else
          for (var index = 0; index < routine.exercises.length; index++)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: RoutineExerciseTile(
                ordinal: index + 1,
                exercise: routine.exercises[index],
              ),
            ),
      ],
    );
  }
}
