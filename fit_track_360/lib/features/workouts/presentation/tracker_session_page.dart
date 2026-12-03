import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/permissions/permission_rationale.dart';
import '../../../core/widgets/permission_denied_notice.dart';
import '../../../core/widgets/guarded_pop_scope.dart';
import '../../../core/widgets/offline_banner.dart';
import '../../../design_system/components/app_snack_bar.dart';
import '../../../design_system/components/glass_surface.dart';
import '../../../design_system/components/page_header.dart';
import '../../../design_system/components/primary_button.dart';
import '../../../design_system/components/secondary_button.dart';
import '../../../design_system/components/status_banner.dart';
import '../../../design_system/templates/app_scaffold_template.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../../design_system/tokens/app_typography.dart';
import '../../exercises/data/exercise.dart';
import '../../exercises/data/exercises_api.dart';
import '../../exercises/presentation/widgets/exercise_media_view.dart';
import '../data/geolocator_tracker_location_provider.dart';
import '../data/workouts_api.dart';
import '../data/workouts_repository_impl.dart';
import '../domain/tracker_location_provider.dart';
import '../domain/workout_session_draft.dart';
import '../domain/workouts_repository.dart';
import 'tracker_page.dart';
import 'tracker_view_model.dart';
import 'widgets/exercise_instructions_sheet.dart';
import 'widgets/exercise_picker_sheet.dart';
import 'widgets/tracker_location_section.dart';
import 'widgets/workout_dialogs.dart';

/// Ruta del tracker («Iniciar entrenamiento»). Igual a `appTrackerPath` del router.
const workoutTrackerRoute = '/app/tracker';

/// Argumentos opcionales al abrir `/app/tracker`.
///
/// [draft] viene de una rutina o de «Repetir»; [exercise], de un ejercicio
/// del catálogo. Sin ninguno, el tracker pide elegir un ejercicio.
class TrackerSessionArgs {
  const TrackerSessionArgs({this.exercise, this.draft});

  final Exercise? exercise;
  final WorkoutSessionDraft? draft;
}

/// Host que conecta [TrackerViewModel] con la UI del tracker.
class TrackerSessionPage extends StatefulWidget {
  const TrackerSessionPage({
    super.key,
    this.args,
    this.workoutsRepository,
    this.exercisesApi,
    this.locationProvider,
    this.apiClient,
    this.connectivityService,
  });

  final TrackerSessionArgs? args;
  final WorkoutsRepository? workoutsRepository;
  final ExercisesApi? exercisesApi;
  final TrackerLocationProvider? locationProvider;
  final ApiClient? apiClient;

  /// Fuente del banner «Sin conexión»; por defecto [ConnectivityService].
  final ConnectivityService? connectivityService;

  @override
  State<TrackerSessionPage> createState() => _TrackerSessionPageState();
}

class _TrackerSessionPageState extends State<TrackerSessionPage> {
  ApiClient? _ownedClient;
  TrackerViewModel? _viewModel;
  bool _leaving = false;

  final _notesController = TextEditingController();
  final _manualZoneController = TextEditingController();

  ApiClient get _client => widget.apiClient ?? (_ownedClient ??= ApiClient());

  late final ExercisesApi _exercisesApi =
      widget.exercisesApi ?? ExercisesApi(_client);
  late final ConnectivityService _connectivity =
      widget.connectivityService ?? ConnectivityService();

  @override
  void initState() {
    super.initState();
    final args = widget.args;
    if (args?.draft case final draft? when draft.exercises.isNotEmpty) {
      _start(
        TrackerExercisePlan.listFromDraft(draft),
        routineId: draft.routineId,
        notes: draft.notes,
      );
    } else if (args?.exercise case final exercise?) {
      _start([TrackerExercisePlan.fromExercise(exercise)]);
    }
  }

  void _start(
    List<TrackerExercisePlan> plans, {
    String? routineId,
    String? notes,
  }) {
    final vm = TrackerViewModel.plan(
      repository:
          widget.workoutsRepository ??
          ApiWorkoutsRepository(WorkoutsApi(_client)),
      locationProvider:
          widget.locationProvider ?? GeolocatorTrackerLocationProvider(),
      exercises: plans,
      routineId: routineId,
    );
    final trimmed = notes?.trim();
    if (trimmed != null && trimmed.isNotEmpty) vm.updateNotes(trimmed);
    vm.addListener(_onVm);
    _viewModel = vm;
    _notesController.text = vm.notes;
    _loadExerciseDetails(vm);
  }

  /// Los ejercicios de una rutina llegan solo con id y nombre: se completa
  /// la imagen y las etiquetas desde el catálogo, sin bloquear el tracker.
  Future<void> _loadExerciseDetails(TrackerViewModel vm) async {
    for (final id in vm.exerciseIdsWithoutDetails) {
      try {
        final exercise = await _exercisesApi.fetchById(id);
        if (!mounted || _viewModel != vm) return;
        vm.attachExerciseDetails(id, exercise);
      } on SessionExpiredException {
        if (mounted) context.go('/login');
        return;
      } catch (_) {
        // Sin detalle se muestra el nombre y el marcador de imagen.
      }
    }
  }

  void _onVm() {
    final vm = _viewModel;
    if (vm == null || !mounted) return;
    if (vm.sessionExpired) {
      context.go('/login');
      return;
    }
    if (_notesController.text != vm.notes) {
      _notesController.value = TextEditingValue(
        text: vm.notes,
        selection: TextSelection.collapsed(offset: vm.notes.length),
      );
    }
    if (_manualZoneController.text != vm.manualZone) {
      _manualZoneController.value = TextEditingValue(
        text: vm.manualZone,
        selection: TextSelection.collapsed(offset: vm.manualZone.length),
      );
    }
    setState(() {});
  }

  Future<void> _pickExercise() async {
    final exercise = await showExercisePickerSheet(context, api: _exercisesApi);
    if (exercise == null || !mounted) return;
    final plan = TrackerExercisePlan.fromExercise(exercise);
    final vm = _viewModel;
    if (vm == null) {
      setState(() => _start([plan]));
    } else {
      vm.replaceCurrentExercise(plan);
    }
  }

  Future<void> _finish() async {
    final vm = _viewModel;
    if (vm == null) return;
    // Las series no completadas se descartan: se avisa antes de guardar.
    final pending = vm.pendingSetCount;
    if (pending > 0 && vm.completedSetCount > 0) {
      final confirmed = await showFinishWithPendingSetsDialog(
        context,
        pendingSets: pending,
      );
      if (!confirmed || !mounted) return;
    }
    final id = await vm.finishSession();
    if (!mounted) return;
    if (id != null) {
      _leaving = true;
      context.go('/app/entrenamientos/$id');
      return;
    }
    if (vm.finishError case final error?) {
      showAppSnackBar(
        context,
        message: error,
        variant: StatusBannerVariant.danger,
      );
    }
  }

  /// Salir con una sesión activa pide confirmación (botón y gesto del
  /// sistema); sin sesión sale directo.
  Future<void> _requestExit() async {
    if (_viewModel != null && !_leaving) {
      final discard = await showDiscardSessionDialog(context);
      if (!discard || !mounted) return;
    }
    setState(() => _leaving = true);
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/app');
    }
  }

  /// «Reintentar» del banner sin conexión: completa los datos del catálogo
  /// que no llegaron. La sesión en curso vive en memoria y no se recarga.
  void _retryAfterOffline() {
    final vm = _viewModel;
    if (vm != null) _loadExerciseDetails(vm);
  }

  Widget _offlineBanner() =>
      OfflineBanner(service: _connectivity, onRetry: _retryAfterOffline);

  /// P2: pantalla previa solo si el sistema va a preguntar. Con el permiso ya
  /// negado para siempre o el GPS apagado se pide la ubicación directo para
  /// que el aviso explique cómo activarla.
  Future<void> _requestGps() async {
    final vm = _viewModel;
    if (vm == null || vm.locatingGps) return;
    final access = await vm.checkLocationAccess();
    if (!mounted || _viewModel != vm) return;
    if (access == TrackerLocationAccess.needsPrompt) {
      final accepted = await showPermissionRationaleDialog(
        context,
        PermissionRationales.location,
      );
      if (!accepted || !mounted || _viewModel != vm) return;
    }
    await vm.requestGpsLocation();
  }

  /// Aviso de P2 según el motivo: qué pasó, alternativa manual y la acción
  /// que lo resuelve (ajustes de la app, ajustes de ubicación o reintentar).
  Widget? _locationNotice(TrackerViewModel vm) {
    final issue = vm.locationIssue;
    if (issue == null || vm.locationMode != TrackerLocationMode.gps) {
      return null;
    }
    final (title, message, secondaryLabel, onSecondary) = switch (issue) {
      TrackerLocationIssue.serviceDisabled => (
        'Ubicación apagada',
        'Activa la ubicación del dispositivo para usar el GPS, o escribe la '
            'zona a mano.',
        'Activar ubicación',
        vm.openSystemLocationSettings,
      ),
      TrackerLocationIssue.denied => (
        'Permiso de ubicación denegado',
        'Puedes escribir la zona a mano, guardar sin ubicación o volver a '
            'intentarlo y permitir el acceso.',
        'Reintentar',
        _requestGps,
      ),
      TrackerLocationIssue.permanentlyDenied => (
        'Permiso de ubicación denegado',
        'El sistema ya no pregunta por la ubicación. Para usar el GPS, toca '
            '«Abrir ajustes» y permite la ubicación para FitTrack360. '
            'Mientras, escribe la zona a mano.',
        'Abrir ajustes',
        vm.openLocationAppSettings,
      ),
      TrackerLocationIssue.unavailable => (
        'Sin ubicación',
        'No se pudo obtener tu ubicación a tiempo. Escribe la zona a mano o '
            'vuelve a intentarlo.',
        'Reintentar',
        _requestGps,
      ),
    };
    return PermissionDeniedNotice(
      key: const Key('tracker-location-notice'),
      title: title,
      message: message,
      icon: Icons.location_off_outlined,
      actionLabel: 'Escribir la zona',
      onAction: vm.useManualZone,
      secondaryActionLabel: secondaryLabel,
      onSecondaryAction: () => onSecondary(),
    );
  }

  void _openInstructions() {
    showExerciseInstructionsSheet(
      context,
      instructions: _viewModel?.instructionsText,
    );
  }

  @override
  void dispose() {
    _viewModel?.removeListener(_onVm);
    _viewModel?.dispose();
    _notesController.dispose();
    _manualZoneController.dispose();
    _ownedClient?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GuardedPopScope(
      canPop: _leaving || _viewModel == null,
      onBlockedPop: _requestExit,
      child: _viewModel == null ? _chooseExercise() : _tracker(_viewModel!),
    );
  }

  Widget _chooseExercise() {
    return AppScaffoldTemplate(
      header: PageHeader(title: 'Iniciar entrenamiento', onBack: _requestExit),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
            AppSpacing.lg,
          ),
          children: [
            _offlineBanner(),
            const SizedBox(height: AppSpacing.xs),
            GlassSurface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.fitness_center_rounded,
                    color: AppColors.accentSilver,
                    size: 32,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Semantics(
                    header: true,
                    child: Text(
                      'Elige un ejercicio para empezar',
                      textAlign: TextAlign.center,
                      style: AppTypography.sectionTitle,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'El cronómetro arranca cuando lo eliges. También puedes '
                    'entrenar una de tus rutinas.',
                    textAlign: TextAlign.center,
                    style: AppTypography.caption,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  PrimaryButton(
                    label: 'Elegir ejercicio',
                    onPressed: _pickExercise,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  SecondaryButton(
                    label: 'Ver rutinas',
                    icon: Icons.list_alt_rounded,
                    expand: true,
                    onPressed: () => context.push('/app/rutinas'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tracker(TrackerViewModel vm) {
    final finishing = vm.finishState.isLoading;
    final data = vm.exerciseData;
    final exercise = vm.currentExercise;
    final multiple = vm.exerciseCount > 1;

    return TrackerPage(
      exercise: TrackerExerciseData(
        name: data.name,
        tags: data.tags,
        progressLabel: data.progressLabel,
        media: exercise == null
            ? null
            : ExerciseMediaView(
                key: ValueKey('tracker-media-${exercise.id}'),
                exercise: exercise,
                animate: true,
              ),
      ),
      elapsedLabel: vm.elapsedLabel,
      isTimerRunning: vm.isSessionTimerRunning,
      restRemainingLabel: vm.restRemainingLabel,
      isRestRunning: vm.isRestRunning,
      selectedRestSeconds: vm.selectedRestSeconds,
      restPresetSeconds: vm.restPresetSeconds,
      sets: vm.setItems,
      units: vm.units,
      notesController: _notesController,
      notesError: vm.notesError,
      locationMode: vm.locationMode,
      gpsStatusLabel: vm.gpsStatusLabel,
      locationNotice: _locationNotice(vm),
      hasGpsLocation:
          vm.locationMode == TrackerLocationMode.gps &&
          vm.capturedLocation != null,
      onClearGps: vm.clearGpsLocation,
      manualZoneController: _manualZoneController,
      isFinishing: finishing,
      banner: _offlineBanner(),
      onBack: _requestExit,
      onChangeExercise: _pickExercise,
      onPreviousExercise: multiple && vm.hasPreviousExercise
          ? vm.previousExercise
          : null,
      onNextExercise: multiple && vm.hasNextExercise ? vm.nextExercise : null,
      onOpenInstructions: _openInstructions,
      onToggleTimer: vm.toggleSessionTimer,
      onResetTimer: vm.resetSessionTimer,
      onToggleRestTimer: vm.toggleRestTimer,
      onResetRestTimer: vm.resetRestTimer,
      onSelectRestPreset: vm.selectRestPreset,
      onSetWeightChanged: vm.setWeightText,
      onSetRepsChanged: vm.setRepsText,
      onIncrementWeight: vm.incrementWeight,
      onDecrementWeight: vm.decrementWeight,
      onIncrementReps: vm.incrementReps,
      onDecrementReps: vm.decrementReps,
      onToggleSetCompleted: vm.toggleSetCompleted,
      onRemoveSet: vm.removeSet,
      onAddSet: vm.addSet,
      onNotesChanged: vm.updateNotes,
      onLocationModeChanged: vm.setLocationMode,
      onRequestGps: vm.locatingGps ? null : _requestGps,
      onManualZoneChanged: vm.updateManualZone,
      onFinishSession: _finish,
    );
  }
}
