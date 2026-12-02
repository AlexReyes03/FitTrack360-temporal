import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/async_state.dart';
import '../../../core/network/api_client.dart';
import '../../../core/widgets/remote_state_views.dart';
import '../../../design_system/components/page_header.dart';
import '../../../design_system/templates/app_scaffold_template.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../auth/data/auth_api.dart';
import '../data/routines_api.dart';
import '../data/routines_reader.dart';
import 'widgets/routine_card.dart';

class RoutinesPage extends StatefulWidget {
  const RoutinesPage({super.key, this.reader});

  final RoutinesReader? reader;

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

  AsyncState<List<RoutineSummary>> _state = const AsyncLoading();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ownedClient?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _state = const AsyncLoading());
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

  String _message(Object error) {
    return error is AuthApiException ? error.message : 'No se pudo conectar';
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffoldTemplate(
      header: PageHeader(
        title: 'Rutinas',
        subtitle: 'Tus plantillas de entrenamiento.',
        onBackFallback: () => context.go('/app'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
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
    );
  }
}
