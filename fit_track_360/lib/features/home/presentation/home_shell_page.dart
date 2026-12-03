import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/async_state.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/network/remote_error_message.dart';
import '../../../core/notifications/local_reminder_service.dart';
import '../../../core/notifications/reminder_service.dart';
import '../../../core/session_storage.dart';
import '../../../core/widgets/offline_banner.dart';
import '../../../design_system/components/secondary_button.dart';
import '../../../design_system/components/status_banner.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../notifications/data/push_device_lifecycle_service.dart';
import '../../notifications/presentation/notifications_scope.dart';
import '../../notifications/presentation/push_device_scope.dart';
import '../../settings/data/utc_offset_api_repository.dart';
import '../../settings/domain/utc_offset_sync.dart';
import '../data/dashboard_api_repository.dart';
import '../data/pedometer_steps_sensor.dart';
import '../domain/steps_sensor.dart';
import 'home_dashboard_view_model.dart';
import 'widgets/app_shell_tab_scope.dart';
import 'widgets/dashboard_block_shell.dart';
import 'widgets/dashboard_metric_card.dart';
import 'widgets/dashboard_nutrition_card.dart';
import 'widgets/dashboard_session_card.dart';
import 'widgets/dashboard_steps_card.dart';
import 'widgets/home_dashboard_content.dart';
import 'widgets/quick_actions_row.dart';

/// Vista de Inicio dentro del shell persistente.
///
/// Carga el perfil con el cliente HTTP y muestra el dashboard. El cierre de
/// sesión vive en Perfil. Muestra [OfflineBanner] sin red y recarga el perfil
/// y el dashboard al recuperarla, al deslizar hacia abajo y al volver a la
/// pestaña Inicio desde otra (vía [AppShellTabScope]).
class HomeShellPage extends StatefulWidget {
  const HomeShellPage({
    super.key,
    this.apiClient,
    this.sessionStorage,
    this.connectivityService,
    this.dashboardViewModel,
    this.stepsSensor,
    this.pushDeviceService,
    this.utcOffsetSync,
    this.reminderService,
    this.clock,
  });

  /// Dependencias sustituibles en pruebas; por defecto usa las reales.
  final ApiClient? apiClient;
  final SessionStorage? sessionStorage;
  final ConnectivityService? connectivityService;
  final HomeDashboardViewModel? dashboardViewModel;
  final StepsSensor? stepsSensor;
  final PushDeviceLifecycle? pushDeviceService;

  /// Envía el desfase UTC del dispositivo a la configuración (A-13).
  final UtcOffsetSync? utcOffsetSync;

  /// Recordatorio diario (P3); inyectable en pruebas.
  final ReminderService? reminderService;

  /// Hora actual; inyectable en pruebas del recordatorio dentro de la app.
  final DateTime Function()? clock;

  @override
  State<HomeShellPage> createState() => _HomeShellPageState();
}

class _HomeShellPageState extends State<HomeShellPage>
    with WidgetsBindingObserver {
  late final SessionStorage _storage =
      widget.sessionStorage ?? appSessionStorage;
  late final ApiClient _api = widget.apiClient ?? ApiClient(storage: _storage);
  late final ConnectivityService _connectivity =
      widget.connectivityService ?? ConnectivityService();
  late final UtcOffsetSync _utcOffsetSync =
      widget.utcOffsetSync ??
      UtcOffsetSync(repository: UtcOffsetApiRepository(_api));
  PushDeviceLifecycle? _pushDeviceService;
  PushDeviceLifecycle? _ownedPushDeviceService;
  bool _didInitializeDependencies = false;
  late final HomeDashboardViewModel _dashboard;
  late final bool _ownsDashboard;
  StreamSubscription<bool>? _connectivitySubscription;
  ValueListenable<int>? _shellTab;
  int? _lastShellTab;

  late final ReminderService _reminders =
      widget.reminderService ?? LocalReminderService();

  String? _displayName;
  bool _loadingProfile = false;

  /// Recordatorio activo en Perfil (`notificationsEnabled`).
  bool _reminderEnabled = false;

  /// Permiso de notificaciones cuando el recordatorio está activo y el
  /// sistema no deja mostrarlo; `null` si no hay que avisar (P3).
  ReminderPermission? _inAppReminder;
  bool _inAppReminderDismissed = false;

  /// El aviso diario ya se reprogramó en esta apertura de la app.
  bool _reminderScheduled = false;

  /// Evita navegar dos veces a login cuando perfil y dashboard expiran juntos.
  bool _redirectingToLogin = false;

  PushDeviceLifecycle _resolvePushDeviceService() {
    final resolved = _pushDeviceService;
    if (resolved != null) return resolved;
    final service =
        widget.pushDeviceService ??
        PushDeviceScope.maybeOf(context) ??
        (_ownedPushDeviceService = PushDeviceLifecycleService.fromClient(
          _api,
          storage: _storage,
        ));
    _pushDeviceService = service;
    return service;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.dashboardViewModel != null) {
      _dashboard = widget.dashboardViewModel!;
      _ownsDashboard = false;
    } else {
      _dashboard = HomeDashboardViewModel(
        repository: DashboardApiRepository.fromClient(_api),
        stepsSensor: widget.stepsSensor ?? PedometerStepsSensor(),
      );
      _ownsDashboard = true;
    }
    _dashboard.addListener(_onDashboardChanged);
    _connectivitySubscription = _connectivity.onStatusChange.listen((online) {
      if (online) {
        if (_displayName == null) _loadProfile();
        unawaited(_dashboard.load());
      }
    }, onError: (_) {});
    unawaited(_dashboard.load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didInitializeDependencies) return;
    _didInitializeDependencies = true;
    _resolvePushDeviceService();
    _loadProfile();
    final shellTab = _shellTab = AppShellTabScope.maybeOf(context);
    if (shellTab != null) {
      _lastShellTab = shellTab.value;
      shellTab.addListener(_onShellTabChanged);
    }
  }

  /// Al regresar a Inicio desde otra pestaña refresca perfil y resumen, por si
  /// el usuario registró una comida, un entrenamiento o cambió sus metas.
  void _onShellTabChanged() {
    final tab = _shellTab?.value;
    final previous = _lastShellTab;
    _lastShellTab = tab;
    if (tab == appShellHomeTabIndex && previous != appShellHomeTabIndex) {
      unawaited(_refreshAll());
    }
  }

  void _onDashboardChanged() {
    if (_dashboard.sessionExpired) _goToLogin();
  }

  void _goToLogin() {
    if (_redirectingToLogin || !mounted) return;
    _redirectingToLogin = true;
    context.go('/login');
  }

  /// Al volver a la app el dispositivo pudo cambiar de zona (viaje u horario
  /// de verano): se reenvía el desfase solo si cambió.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_utcOffsetSync.sync());
      // Pudo volver de los ajustes del sistema con otro permiso.
      unawaited(_checkReminder());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _connectivitySubscription?.cancel();
    _shellTab?.removeListener(_onShellTabChanged);
    _dashboard.removeListener(_onDashboardChanged);
    if (_ownsDashboard) {
      _dashboard.dispose();
    }
    final ownedPush = _ownedPushDeviceService;
    if (ownedPush != null) {
      unawaited(ownedPush.dispose());
    }
    _api.dispose();
    super.dispose();
  }

  /// [syncPush] en `false` solo actualiza el saludo: al refrescar (deslizar o
  /// volver a Inicio) el ciclo de vida FCM sigue en manos de Perfil.
  Future<void> _loadProfile({bool syncPush = true}) async {
    // Dos cargas simultaneas con ID token vencido fuerzan un solo refresh.
    if (_loadingProfile) return;
    _loadingProfile = true;
    try {
      final profile = await _api.me();
      if (!mounted) return;
      setState(() => _displayName = profile.displayName);
      _reminderEnabled = profile.notificationsEnabled;
      unawaited(_checkReminder());
      // A-13: los recordatorios usan el mismo día local que este dashboard.
      unawaited(_utcOffsetSync.syncFromProfile(profile.utcOffsetMinutes));
      if (syncPush) {
        unawaited(_syncPushSilently(profile.notificationsEnabled));
      }
    } on SessionExpiredException {
      _goToLogin();
    } catch (_) {
      // Sin red o perfil no disponible: se mantiene el saludo generico.
    } finally {
      _loadingProfile = false;
    }
  }

  /// P3 sin permiso: el recordatorio se muestra aquí al abrir la app
  /// (degradación) y se informa que las notificaciones están apagadas en el
  /// sistema (regla 5). Con permiso, se asegura que el aviso diario esté
  /// programado (por ejemplo, tras activarlo en los ajustes).
  Future<void> _checkReminder() async {
    ReminderPermission? inApp;
    if (_reminderEnabled) {
      try {
        if (await _reminders.isSupported()) {
          final permission = await _reminders.checkPermission();
          if (permission == ReminderPermission.granted) {
            if (!_reminderScheduled) {
              _reminderScheduled = true;
              await _reminders.scheduleDaily(
                hour: reminderHour,
                minute: reminderMinute,
              );
            }
          } else {
            _reminderScheduled = false;
            // Igual que la notificación: solo a la hora del recordatorio o
            // después, el mismo día.
            final now = (widget.clock ?? DateTime.now)();
            final due =
                now.hour > reminderHour ||
                (now.hour == reminderHour && now.minute >= reminderMinute);
            if (due) inApp = permission;
          }
        }
      } catch (_) {
        // Sin plugin no hay aviso que mostrar.
      }
    }
    if (!mounted || inApp == _inAppReminder) return;
    setState(() => _inAppReminder = inApp);
  }

  Widget _inAppReminderBanner(ReminderPermission permission) {
    final permanent = permission == ReminderPermission.permanentlyDenied;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.base),
      child: StatusBanner(
        key: const Key('home-in-app-reminder'),
        variant: StatusBannerVariant.warning,
        icon: Icons.notifications_off_outlined,
        title: 'Recordatorio diario',
        message:
            'Registra tu entrenamiento o tu comida de hoy para mantener tu '
            'constancia. Las notificaciones de FitTrack360 están apagadas en '
            'el sistema, por eso te lo recordamos aquí.',
        action: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (permanent)
              SecondaryButton(
                label: 'Abrir ajustes',
                expand: true,
                onPressed: () => unawaited(_reminders.openSystemSettings()),
              ),
            if (permanent) const SizedBox(height: AppSpacing.xs),
            SecondaryButton(
              label: 'Entendido',
              expand: true,
              onPressed: () => setState(() => _inAppReminderDismissed = true),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _syncPushSilently(bool notificationsEnabled) async {
    try {
      await _resolvePushDeviceService().syncForActiveSession(
        notificationsEnabled: notificationsEnabled,
        requestPermissionIfNeeded: false,
      );
    } catch (_) {
      // Sin Play Services, APNs o red: se degrada en silencio.
    }
  }

  Future<void> _retryAll() async {
    await Future.wait([_loadProfile(), _dashboard.load()]);
  }

  Future<void> _refreshAll() async {
    await Future.wait([_loadProfile(syncPush: false), _dashboard.refresh()]);
  }

  /// Pull-to-refresh: además del resumen, actualiza el badge de la campana
  /// (QA-12, H-02). Al volver a la pestaña el shell ya lo refresca.
  Future<void> _pullToRefresh() async {
    final notifications = NotificationsScope.maybeOf(context);
    await Future.wait([
      _refreshAll(),
      if (notifications != null && !notifications.sessionExpired)
        notifications.refreshUnreadCount(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OfflineBanner(service: _connectivity, onRetry: _retryAll),
          Expanded(
            child: ListenableBuilder(
              listenable: _dashboard,
              builder: (context, _) {
                return RefreshIndicator(
                  onRefresh: _pullToRefresh,
                  color: AppColors.accentWhite,
                  backgroundColor: AppColors.bgMid,
                  child: SingleChildScrollView(
                    // Guarda el offset en el PageStorage de la ruta de Inicio:
                    // si el Scrollable se vuelve a crear (p. ej. al reconstruir
                    // el shell), recupera la posición en vez de volver arriba
                    // (#252).
                    key: homeDashboardScrollKey,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_inAppReminder case final permission?
                            when !_inAppReminderDismissed)
                          _inAppReminderBanner(permission),
                        HomeDashboardContent(
                          displayName: _displayName,
                          loadErrorMessage: remoteErrorMessage(
                            _dashboard.loadError,
                          ),
                          nutritionStatus: _blockStatus(_dashboard.nutrition),
                          nutritionData:
                              _dashboard.nutrition.dataOrNull ??
                              DashboardNutritionData.preview,
                          onRetryNutrition: _dashboard.load,
                          sessionStatus: _blockStatus(_dashboard.session),
                          sessionData:
                              _dashboard.session.dataOrNull ??
                              DashboardSessionData.preview,
                          onRetrySession: _dashboard.load,
                          metricStatus: _blockStatus(_dashboard.metric),
                          metricData:
                              _dashboard.metric.dataOrNull ??
                              DashboardMetricData.preview,
                          onRetryMetric: _dashboard.load,
                          stepsStatus: _blockStatus(_dashboard.steps),
                          stepsData:
                              _dashboard.steps.dataOrNull ??
                              DashboardStepsData.preview,
                          stepsUnavailable: _dashboard.stepsUnavailable,
                          stepsUnavailableReason:
                              _dashboard.stepsUnavailableReason,
                          stepsNeedPermission: _dashboard.stepsNeedPermission,
                          stepsCanOpenSettings: _dashboard.stepsCanOpenSettings,
                          onRetrySteps: _dashboard.retrySteps,
                          onEnableSteps: _dashboard.enableSteps,
                          onOpenStepsSettings: () =>
                              unawaited(_dashboard.openStepsSettings()),
                          onOpenWorkout: () =>
                              context.go('/app/entrenamientos'),
                          onOpenMeals: () => context.go('/app/comidas'),
                          onOpenPhoto: () => context.push('/app/foto'),
                          onOpenProgress: () => context.go('/app/progreso'),
                        ),
                        const SizedBox(height: 18),
                        // Accesos al tracker y a Rutinas, no cubiertos por
                        // DashboardQuickActions (#228).
                        QuickActionsRow(
                          title: null,
                          actions: [
                            QuickActionItem(
                              label: 'Entrenar ahora',
                              subtitle: 'Registra tus series en vivo',
                              icon: Icons.timer_outlined,
                              onTap: () => context.push('/app/tracker'),
                            ),
                            QuickActionItem(
                              label: 'Rutinas',
                              subtitle: 'Entrena con tus plantillas',
                              icon: Icons.list_alt_rounded,
                              onTap: () => context.push('/app/rutinas'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Clave de [PageStorage] del scroll del dashboard de Inicio (#252).
const homeDashboardScrollKey = PageStorageKey<String>('home-dashboard-scroll');

DashboardBlockStatus _blockStatus<T>(AsyncState<T> state) {
  return switch (state) {
    AsyncLoading<T>() => DashboardBlockStatus.loading,
    AsyncError<T>() => DashboardBlockStatus.error,
    AsyncEmpty<T>() => DashboardBlockStatus.empty,
    AsyncData<T>() => DashboardBlockStatus.data,
  };
}
