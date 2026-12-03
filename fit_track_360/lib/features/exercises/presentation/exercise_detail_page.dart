import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/async_state.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/widgets/offline_banner.dart';
import '../../../core/widgets/remote_state_views.dart';
import '../../../design_system/components/glass_surface.dart';
import '../../../design_system/components/page_header.dart';
import '../../../design_system/templates/app_scaffold_template.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_radii.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../../design_system/tokens/app_typography.dart';
import '../../auth/data/auth_api.dart';
import '../data/exercise.dart';
import '../data/exercise_labels.dart';
import '../data/exercises_api.dart';
import 'widgets/exercise_media_view.dart';
import 'widgets/exercise_tag.dart';
import 'exercise_display_name.dart';

/// Detalle de un ejercicio: media, instrucciones, pasos, músculos y atribución.
///
/// Los campos opcionales se ocultan cuando llegan nulos o vacíos.
class ExerciseDetailPage extends StatefulWidget {
  const ExerciseDetailPage({
    super.key,
    required this.exerciseId,
    this.api,
    this.connectivityService,
  });

  final String exerciseId;

  final ExercisesApi? api;

  /// Fuente de conectividad del banner offline; inyectable en pruebas.
  final ConnectivityService? connectivityService;

  @override
  State<ExerciseDetailPage> createState() => _ExerciseDetailPageState();
}

class _ExerciseDetailPageState extends State<ExerciseDetailPage> {
  /// Lado máximo del GIF/imagen del ejercicio.
  static const double _mediaMaxSize = 320;

  late final ApiClient? _ownedClient = widget.api == null ? ApiClient() : null;
  late final ExercisesApi _api = widget.api ?? ExercisesApi(_ownedClient!);

  AsyncState<Exercise> _state = const AsyncLoading<Exercise>();
  int _requestId = 0;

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
    final requestId = ++_requestId;
    setState(() => _state = const AsyncLoading<Exercise>());
    try {
      final exercise = await _api.fetchById(widget.exerciseId);
      if (!mounted || requestId != _requestId) return;
      setState(() => _state = AsyncData<Exercise>(exercise));
    } on SessionExpiredException {
      if (mounted) context.go('/login');
    } catch (error, stackTrace) {
      if (!mounted || requestId != _requestId) return;
      setState(() => _state = AsyncError<Exercise>(error, stackTrace));
    }
  }

  void _goBack() {
    if (context.canPop()) {
      context.pop();
      return;
    }
    context.go('/app/ejercicios');
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffoldTemplate(
      header: PageHeader(title: 'Ejercicio', onBack: _goBack),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSpacing.contentMaxWidth,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OfflineBanner(
                  service: widget.connectivityService,
                  onRetry: _load,
                ),
                Expanded(
                  child: _state.when(
                    loading: () => _centered(
                      const RemoteLoadingView(message: 'Cargando ejercicio…'),
                    ),
                    data: (exercise) => _detail(exercise),
                    error: (error, _) => _error(error),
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

  Widget _detail(Exercise exercise) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.lg,
      ),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: _mediaMaxSize,
              maxHeight: _mediaMaxSize,
            ),
            child: AspectRatio(
              aspectRatio: 1,
              child: ExerciseMediaView(
                exercise: exercise,
                animate: true,
                semanticLabel:
                    'Demostración del ejercicio ${exerciseTitle(exercise)}',
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(exerciseTitle(exercise), style: AppTypography.headline),
        if (exercise.nameEs != null) ...[
          const SizedBox(height: AppSpacing.xxs),
          Text(
            exerciseDisplayName(exercise.name),
            style: AppTypography.body.copyWith(color: AppColors.textSecondary),
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            ExerciseTag(translateBodyPart(exercise.bodyPart), highlight: true),
            ExerciseTag(translateEquipment(exercise.equipment)),
          ],
        ),
        _section('Ficha', _facts(exercise)),
        if (exercise.instructionsSummaryEs case final instructions?)
          _section('Instrucciones', Text(instructions)),
        if (exercise.instructionStepsEs.isNotEmpty)
          _section('Pasos', _steps(exercise.instructionStepsEs)),
        if (_secondaryMuscles(exercise).isNotEmpty)
          _section(
            'Músculos',
            Text(
              '${ExerciseFieldLabels.secondaryMuscles}: '
              '${_secondaryMuscles(exercise).join(', ')}',
            ),
          ),
        if (exercise.commonErrors != null)
          _section('Errores comunes', Text(exercise.commonErrors!)),
        const SizedBox(height: AppSpacing.sm),
        _attribution(exercise.attribution),
      ],
    );
  }

  Widget _section(String title, Widget child) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: GlassSurface(
        radius: AppRadii.inner,
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: AppTypography.cardTitle),
            ),
            const SizedBox(height: AppSpacing.xs),
            DefaultTextStyle.merge(
              style: AppTypography.body.copyWith(
                color: AppColors.textSecondary,
              ),
              child: child,
            ),
          ],
        ),
      ),
    );
  }

  Widget _steps(List<String> steps) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < steps.length; index++)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 22, child: Text('${index + 1}.')),
                Expanded(child: Text(steps[index])),
              ],
            ),
          ),
      ],
    );
  }

  /// Datos con los mismos nombres que los filtros del catálogo.
  Widget _facts(Exercise exercise) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${ExerciseFieldLabels.bodyPart}: '
          '${translateBodyPart(exercise.bodyPart)}',
        ),
        Text(
          '${ExerciseFieldLabels.equipment}: '
          '${translateEquipment(exercise.equipment)}',
        ),
        Text(
          '${ExerciseFieldLabels.target}: ${translateTarget(exercise.target)}',
        ),
        if (exercise.level != null)
          Text(
            '${ExerciseFieldLabels.level}: ${translateLevel(exercise.level!)}',
          ),
      ],
    );
  }

  /// `muscleGroup` y `secondaryMuscles` en una sola lista, sin repetir el
  /// músculo objetivo ni duplicados.
  List<String> _secondaryMuscles(Exercise exercise) {
    final target = translateTarget(exercise.target);
    final labels = <String>{
      if (exercise.muscleGroup != null) translateMuscle(exercise.muscleGroup!),
      ...exercise.secondaryMuscles.map(translateMuscle),
    }..remove(target);
    return labels.toList(growable: false);
  }

  Widget _attribution(String attribution) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(color: AppColors.glassBorder, height: AppSpacing.md),
        Text(
          'Atribución',
          style: AppTypography.micro.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          attribution,
          style: AppTypography.meta.copyWith(
            fontWeight: FontWeight.w400,
            height: 1.4,
          ),
        ),
      ],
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

  Widget _empty() {
    return _centered(
      RemoteEmptyView(
        icon: Icons.fitness_center_rounded,
        title: 'Sin información',
        message: 'Este ejercicio no tiene información para mostrar.',
        actionLabel: 'Volver',
        onAction: _goBack,
      ),
    );
  }

  Widget _error(Object error) {
    return _centered(
      RemoteErrorView(
        title: 'No se pudo cargar el ejercicio',
        message: error is AuthApiException
            ? error.message
            : apiNetworkErrorMessage,
        onRetry: _load,
      ),
    );
  }
}
