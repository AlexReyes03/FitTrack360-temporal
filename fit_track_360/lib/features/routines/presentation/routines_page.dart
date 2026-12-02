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
import '../../../design_system/tokens/app_spacing.dart';
import '../../auth/data/auth_api.dart';
import '../data/routines_api.dart';
import '../data/routines_reader.dart';
import 'widgets/routine_card.dart';

class RoutinesPage extends StatefulWidget {
  const RoutinesPage({super.key, this.reader, this.connectivityService});

  final RoutinesReader? reader;

  /// Fuente del banner «Sin conexión»; por defecto [ConnectivityService].
  final ConnectivityService? connectivityService;

  @override
  State<RoutinesPage> createState() => _RoutinesPageState();
}

class _RoutinesPageState extends State<RoutinesPage> {
  // El cliente solo se crea (y se libera) si la página no recibió un reader.
  late final ApiClient? _ownedClient = widget.reader == null
      ? ApiClient()
      : null;
  late final RoutinesReader _reader =
      widget.reader ?? RoutinesApi(_ownedClient!);
  late final ConnectivityService _connectivity =
      widget.connectivityService ?? ConnectivityService();
  StreamSubscription<bool>? _connectivitySubscription;

  AsyncState<List<RoutineSummary>> _state = const AsyncLoading();

  /// Error de la última recarga con la lista en pantalla (UX-03).
  Object? _refreshError;

  @override
  void initState() {
    super.initState();
    _connectivitySubscription = _connectivity.onStatusChange.listen(
      _onConnectivityChange,
      onError: (_) {}, // Un fallo del plugin no debe tumbar la pantalla.
    );
    _load();
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    _ownedClient?.dispose();
    super.dispose();
  }

  /// Al recuperar la red, recarga solo si la última carga falló.
  void _onConnectivityChange(bool online) {
    if (online && mounted && _state is AsyncError) _load();
  }

  Future<void> _load() async {
    setState(() {
      _state = const AsyncLoading();
      _refreshError = null;
    });
    try {
      final routines = await _reader.list();
      if (!mounted) return;
      setState(() => _state = AsyncState.fromData(routines));
    } on SessionExpiredException {
      if (mounted) context.go('/login');
    } catch (error, stackTrace) {
      if (!mounted) return;
      setState(() => _state = AsyncError(error, stackTrace));
    }
  }

  /// Pull-to-refresh: con la lista (o el vacío) en pantalla recarga sin
  /// pasar por «cargando» y, si falla, la conserva y muestra el error encima.
  Future<void> _refresh() async {
    if (_state is! AsyncData && _state is! AsyncEmpty) return _load();
    try {
      final routines = await _reader.list();
      if (!mounted) return;
      setState(() {
        _state = AsyncState.fromData(routines);
        _refreshError = null;
      });
    } on SessionExpiredException {
      if (mounted) context.go('/login');
    } catch (error) {
      if (!mounted) return;
      setState(() => _refreshError = error);
    }
  }

  String _message(Object error) {
    return error is AuthApiException ? error.message : apiNetworkErrorMessage;
  }

  @override
  Widget build(BuildContext context) {
    final refreshError = _refreshError;
    return AppScaffoldTemplate(
      // Cabecera común de subpantallas (UX-02, #284); sin historial vuelve a
      // Inicio.
      header: PageHeader(
        title: 'Rutinas',
        subtitle: 'Tus plantillas de entrenamiento.',
        onBackFallback: () => context.go('/app'),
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
                  key: const Key('routines-refresh-error'),
                  compact: true,
                  title: 'No se pudo actualizar',
                  message: _message(refreshError),
                  onRetry: _refresh,
                ),
                const SizedBox(height: AppSpacing.sectionGap),
              ],
              // Estados remotos con las vistas comunes del DS (UX-03, QA-07).
              AsyncStateView<List<RoutineSummary>>(
                state: _state,
                loadingMessage: 'Cargando rutinas…',
                emptyTitle: 'Aún no tienes rutinas',
                emptyMessage:
                    'Cuando tengas rutinas guardadas aparecerán aquí para '
                    'entrenarlas.',
                emptyIcon: Icons.list_alt_rounded,
                emptyActionLabel: 'Actualizar',
                onEmptyAction: _load,
                errorBuilder: (error, _) =>
                    RemoteErrorView(message: _message(error), onRetry: _load),
                dataBuilder: (routines) => Column(
                  children: [
                    for (final routine in routines)
                      Padding(
                        padding: const EdgeInsets.only(
                          bottom: AppSpacing.sectionGap,
                        ),
                        child: RoutineCard(
                          routine: routine,
                          onTap: () => context.push(
                            '/app/rutinas/${Uri.encodeComponent(routine.id)}',
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
