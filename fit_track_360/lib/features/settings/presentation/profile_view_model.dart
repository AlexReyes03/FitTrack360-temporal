import 'dart:async';
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';

import '../../../core/async_state.dart';
import '../../../core/network/api_client.dart' show SessionExpiredException;
import '../../../core/notifications/reminder_service.dart';
import '../../../core/security/biometric_service.dart';
import '../../../core/units/units_preference.dart';
import '../../auth/data/logout_service.dart';
import '../../notifications/data/push_device_lifecycle_service.dart';
import '../domain/export_sharer.dart';
import '../domain/profile_repository.dart';
import '../domain/profile_validation.dart';
import '../domain/user_profile.dart';

/// Textos de P3 según `docs/permisos.md` («Si se niega»).
const reminderDeniedMessage =
    'Sin permiso no podemos avisarte fuera de la app. El recordatorio queda '
    'activo y te lo mostramos en Inicio si abres la app a partir de las '
    '20:00.';
const reminderPermanentlyDeniedMessage =
    'Las notificaciones de FitTrack360 están apagadas en el sistema. El '
    'recordatorio queda activo dentro de la app (en Inicio, a partir de las '
    '20:00); para recibirlo como notificación, actívalas en los ajustes.';
const reminderDisabledMessage = 'Recordatorio diario desactivado.';
const reminderScheduleFailedMessage =
    'No se pudo programar el recordatorio diario. Sigue desactivado; intenta '
    'de nuevo.';

/// Confirmación al activar el recordatorio, con la hora en que se programó.
String reminderEnabledMessage() =>
    'Recordatorio diario activado a las ${reminderTimeLabel()}.';

/// Hora del recordatorio en formato de 24 horas («20:00»).
String reminderTimeLabel() =>
    '${reminderHour.toString().padLeft(2, '0')}:'
    '${reminderMinute.toString().padLeft(2, '0')}';

const biometricFailedMessage =
    'No se pudo verificar tu identidad. La confirmación con biometría sigue '
    'desactivada; puedes confirmar como siempre.';
const biometricBlockedMessage =
    'El sistema no permite usar tu huella o rostro con FitTrack360. Revisa '
    'que tengas una registrada y permite Face ID a la app en los ajustes.';
const biometricDeleteFailedMessage =
    'No se pudo verificar tu identidad. Tu cuenta no se eliminó.';
const exportUnavailableMessage =
    'La exportación aún no está disponible. Intenta más tarde.';
const exportShareFailedMessage =
    'No se pudo abrir el menú para compartir. Copia tus datos desde la '
    'ventana que abrimos.';
const saveFailedMessage =
    'No se pudieron guardar los cambios. Intenta de nuevo.';
const formSavedMessage = 'Cambios guardados.';
const preferenceSavedMessage = 'Preferencia guardada.';
const preferenceFailedMessage =
    'No se pudo guardar la preferencia. Intenta de nuevo.';
const deleteAccountFailedMessage =
    'No se pudo eliminar la cuenta. Intenta de nuevo.';
const sessionExpiredMessage = 'Tu sesión expiró. Inicia sesión de nuevo.';

/// Texto del diálogo «Cuenta eliminada» según lo que confirmó el servidor.
/// Con la identidad pendiente (202, QA-06) los datos ya se borraron: no es un
/// error y no se pide reintentar.
String deletedAccountMessage(AccountDeletionResult result) => switch (result) {
  AccountDeletionResult.completed =>
    'El servidor confirmó la eliminación de tu cuenta. Se cerrará la sesión '
        'en este dispositivo.',
  AccountDeletionResult.identityPending =>
    'Eliminamos tu perfil y tus datos. El acceso con tu correo se terminará '
        'de eliminar en cuanto el servicio responda. Se cerrará la sesión en '
        'este dispositivo.',
};

/// Tono del aviso: éxito (neutro con palomita), aviso (ámbar) o error (rojo).
enum ProfileFeedbackKind { success, warning, error }

/// Aviso no bloqueante que la vista muestra junto a la acción que lo causó.
class ProfileFeedback {
  const ProfileFeedback(this.text, this.kind);

  const ProfileFeedback.success(this.text) : kind = ProfileFeedbackKind.success;
  const ProfileFeedback.warning(this.text) : kind = ProfileFeedbackKind.warning;
  const ProfileFeedback.error(this.text) : kind = ProfileFeedbackKind.error;

  final String text;
  final ProfileFeedbackKind kind;
}

class ProfileViewModel extends ChangeNotifier {
  ProfileViewModel({
    required ProfileRepository profileRepository,
    required ReminderService reminderService,
    required BiometricService biometricService,
    required LogoutService logoutService,
    required ExportSharer exportSharer,
    PushDeviceLifecycle? pushDeviceService,
    DateTime Function()? clock,
    UnitsPreference? unitsPreference,
  }) : _repository = profileRepository,
       _reminders = reminderService,
       _biometrics = biometricService,
       _logout = logoutService,
       _sharer = exportSharer,
       _pushLifecycle = pushDeviceService,
       _clock = clock ?? DateTime.now,
       _units = unitsPreference ?? appUnitsPreference;

  final ProfileRepository _repository;
  final ReminderService _reminders;
  final BiometricService _biometrics;
  final LogoutService _logout;
  final ExportSharer _sharer;
  final PushDeviceLifecycle? _pushLifecycle;
  final DateTime Function() _clock;
  final UnitsPreference _units;

  /// Cada perfil leído o guardado publica sus unidades al resto de la app.
  AsyncState<UserProfile> get state => _state;
  set state(AsyncState<UserProfile> value) {
    _state = value;
    final units = value.dataOrNull?.preferences.units;
    if (units != null) _units.update(units);
  }

  AsyncState<UserProfile> _state = const AsyncLoading();

  /// Resumen histórico del último GET; el PATCH no lo trae y no lo borra.
  int? workoutCount;
  bool reminderSupported = false;

  /// Estado del permiso de notificaciones del sistema (P3). Con el
  /// recordatorio activo y sin permiso, la vista avisa que solo se muestra
  /// dentro de la app (regla 5).
  ReminderPermission reminderPermission = ReminderPermission.denied;

  /// O1: `unsupported` oculta la opción; `needsSetup` la muestra deshabilitada
  /// con su explicación.
  BiometricAvailability biometricAvailability =
      BiometricAvailability.unsupported;
  bool get biometricAvailable =>
      biometricAvailability == BiometricAvailability.available;

  /// La biometría quedó bloqueada por el sistema: se ofrece abrir ajustes.
  bool showBiometricSettings = false;
  Map<String, String> fieldErrors = const {};

  /// Regla de guardado: el formulario (nombre, metas y descanso) se guarda
  /// con «Guardar cambios»; unidades e interruptores, al instante.
  bool savingForm = false;
  bool updatingPreferences = false;
  bool exporting = false;
  bool deleting = false;

  /// El API rechazó la sesión: la vista debe volver a `/login`.
  bool sessionExpired = false;

  /// Avisos por sección, para mostrarlos junto a su acción.
  ProfileFeedback? formFeedback;
  ProfileFeedback? preferencesFeedback;
  ProfileFeedback? dataFeedback;
  ProfileFeedback? _lastFeedback;

  /// Texto del aviso más reciente, de cualquier sección.
  String? get message => _lastFeedback?.text;

  /// true cuando el permiso de P3 quedó denegado permanentemente.
  bool showOpenSettings = false;

  bool _disposed = false;

  UserProfile? get profile => state.dataOrNull;

  Future<void> load() async {
    state = const AsyncLoading();
    sessionExpired = false;
    _notify();
    try {
      final result = await _repository.fetchProfile();
      state = AsyncState.fromData(result);
      workoutCount = result?.workoutCount;
      if (result != null && result.preferences.notificationsEnabled) {
        unawaited(_syncPush(notificationsEnabled: true));
      }
    } on SessionExpiredException catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      workoutCount = null;
      sessionExpired = true;
      _notify();
      return;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      workoutCount = null; // El resumen se omite si el API no responde.
    }
    reminderSupported = await _safe(_reminders.isSupported);
    await _readReminderPermission();
    biometricAvailability = await _readBiometricAvailability();
    _notify();
  }

  /// El recordatorio está activo pero las notificaciones del sistema no:
  /// solo se muestra dentro de la app.
  bool get reminderOnlyInApp =>
      reminderSupported &&
      (profile?.preferences.notificationsEnabled ?? false) &&
      reminderPermission != ReminderPermission.granted;

  /// Vuelve a leer los permisos al regresar de los ajustes del sistema. Si el
  /// recordatorio estaba activo y ahora hay permiso, lo programa.
  Future<void> refreshDevicePermissions() async {
    if (profile == null) return;
    final before = reminderPermission;
    await _readReminderPermission();
    biometricAvailability = await _readBiometricAvailability();
    if (reminderPermission == ReminderPermission.granted) {
      showOpenSettings = false;
      if (before != ReminderPermission.granted &&
          (profile?.preferences.notificationsEnabled ?? false)) {
        await _tryScheduleReminder();
      }
    }
    if (biometricAvailable) showBiometricSettings = false;
    _notify();
  }

  Future<void> _readReminderPermission() async {
    if (!reminderSupported) return;
    try {
      reminderPermission = await _reminders.checkPermission();
    } catch (_) {
      reminderPermission = ReminderPermission.denied;
    }
    if (reminderOnlyInApp &&
        reminderPermission == ReminderPermission.permanentlyDenied) {
      showOpenSettings = true;
    }
  }

  Future<BiometricAvailability> _readBiometricAvailability() async {
    try {
      return await _biometrics.availability();
    } catch (_) {
      return BiometricAvailability.unsupported;
    }
  }

  /// Estado del permiso antes de activar el recordatorio: la vista muestra la
  /// pantalla previa solo si el sistema va a preguntar.
  Future<ReminderPermission> reminderPermissionStatus() async {
    try {
      return await _reminders.checkPermission();
    } catch (_) {
      return ReminderPermission.denied;
    }
  }

  /// Vuelve a leer solo el resumen de sesiones (QA-07, #294).
  ///
  /// Registrar o eliminar una sesión ocurre en otra pestaña; Perfil lo llama
  /// al volver a su pestaña. No pasa por loading ni toca [state], así que el
  /// formulario con cambios sin guardar se conserva. Si falla, se queda el
  /// último contador conocido.
  Future<void> refreshWorkoutCount() async {
    if (profile == null) return;
    try {
      final result = await _repository.fetchProfile();
      final count = result?.workoutCount;
      if (count == workoutCount) return;
      workoutCount = count;
      _notify();
    } on SessionExpiredException {
      sessionExpired = true;
      _notify();
    } catch (_) {
      // Best-effort: el contador anterior sigue siendo válido.
    }
  }

  Future<bool> _safe(Future<bool> Function() check) async {
    try {
      return await check();
    } catch (_) {
      return false;
    }
  }

  /// Valida en cliente y, si pasa, envía nombre, metas y descanso. Las
  /// unidades no viajan desde aquí: se guardan al tocarlas.
  Future<bool> save(ProfileForm form) async {
    final current = profile;
    if (current == null || savingForm) return false;
    final result = validateProfileForm(form);
    fieldErrors = result.errors;
    _setFeedback(form: null);
    if (!result.isValid) {
      _notify();
      return false;
    }
    savingForm = true;
    _notify();
    final error = await _patch(
      ProfileUpdate(
        displayName: result.displayName,
        goals: result.goals,
        preferences: current.preferences.copyWith(
          restSeconds: result.restSeconds,
        ),
      ),
    );
    savingForm = false;
    if (error == _PatchResult.ok) {
      _setFeedback(form: const ProfileFeedback.success(formSavedMessage));
    } else if (error == _PatchResult.failed) {
      _setFeedback(form: const ProfileFeedback.error(saveFailedMessage));
    }
    _notify();
    return error == _PatchResult.ok;
  }

  /// El usuario volvió a escribir en el formulario: el aviso del último
  /// guardado ya no describe lo que hay en pantalla, así que se retira.
  void formEdited() {
    if (formFeedback == null) return;
    _setFeedback(form: null);
    _notify();
  }

  Future<void> setWeightUnit(WeightUnit unit) async {
    final current = profile;
    if (current == null || current.preferences.weightUnit == unit) return;
    await _savePreferences(current.preferences.copyWith(weightUnit: unit));
  }

  Future<void> setDistanceUnit(DistanceUnit unit) async {
    final current = profile;
    if (current == null || current.preferences.distanceUnit == unit) return;
    await _savePreferences(current.preferences.copyWith(distanceUnit: unit));
  }

  /// Guarda una preferencia al instante y avisa en su sección.
  ///
  /// Con [confirm] en false no se muestra «Preferencia guardada.» porque
  /// quien llama confirma el cambio con su propio texto.
  Future<bool> _savePreferences(
    UserPreferences preferences, {
    bool confirm = true,
  }) async {
    if (updatingPreferences) return false;
    _setFeedback(preferences: null);
    updatingPreferences = true;
    _notify();
    final result = await _patch(ProfileUpdate(preferences: preferences));
    updatingPreferences = false;
    if (result == _PatchResult.ok && confirm) {
      _setFeedback(
        preferences: const ProfileFeedback.success(preferenceSavedMessage),
      );
    } else if (result == _PatchResult.failed) {
      _setFeedback(
        preferences: const ProfileFeedback.error(preferenceFailedMessage),
      );
    }
    _notify();
    return result == _PatchResult.ok;
  }

  Future<_PatchResult> _patch(ProfileUpdate update) async {
    try {
      final updated = await _repository.updateProfile(update);
      state = AsyncData(updated);
      return _PatchResult.ok;
    } on SessionExpiredException {
      sessionExpired = true;
      return _PatchResult.sessionExpired;
    } catch (_) {
      return _PatchResult.failed;
    }
  }

  /// Reemplaza el aviso de cada sección indicada; el resto queda igual.
  void _setFeedback({
    Object? form = _keep,
    Object? preferences = _keep,
    Object? data = _keep,
  }) {
    ProfileFeedback? apply(Object? next, ProfileFeedback? previous) {
      if (identical(next, _keep)) return previous;
      if (next == null && identical(_lastFeedback, previous)) {
        _lastFeedback = null;
      }
      if (next != null) _lastFeedback = next as ProfileFeedback;
      return next as ProfileFeedback?;
    }

    formFeedback = apply(form, formFeedback);
    preferencesFeedback = apply(preferences, preferencesFeedback);
    dataFeedback = apply(data, dataFeedback);
  }

  /// P3: pedir permiso al activar y guardar al instante, como el resto de
  /// preferencias.
  ///
  /// Devuelve el texto de confirmación que la vista muestra como aviso
  /// efímero cuando el cambio quedó guardado y aplicado en el sistema
  /// (programado o cancelado); null si no hay nada que confirmar (permiso
  /// negado, fallo al guardar o al programar), en cuyo caso el aviso queda en
  /// la sección de preferencias.
  Future<String?> setReminder(bool enabled) async {
    final current = profile;
    if (current == null || !reminderSupported || updatingPreferences) {
      return null;
    }
    _setFeedback(preferences: null);
    showOpenSettings = false;
    if (!enabled) {
      final saved = await _savePreferences(
        current.preferences.copyWith(notificationsEnabled: false),
        confirm: false,
      );
      // Si no se guardó, el interruptor sigue encendido y el aviso programado
      // se conserva para que pantalla y sistema coincidan.
      if (!saved) return null;
      await _cancelReminder();
      await _revokePush();
      _notify();
      return reminderDisabledMessage;
    }
    final ReminderPermission permission;
    try {
      permission = await _reminders.requestPermission();
    } catch (_) {
      _setFeedback(
        preferences: const ProfileFeedback.error(reminderScheduleFailedMessage),
      );
      _notify();
      return null;
    }
    reminderPermission = permission;
    // Con o sin permiso el recordatorio queda activo: sin permiso se muestra
    // dentro de la app (Inicio), que es la degradación de P3.
    final saved = await _savePreferences(
      current.preferences.copyWith(notificationsEnabled: true),
      confirm: false,
    );
    if (!saved) {
      _notify();
      return null;
    }
    switch (permission) {
      case ReminderPermission.granted:
        if (!await _tryScheduleReminder()) {
          await _revertReminder(current.preferences);
          _notify();
          return null;
        }
        await _syncPush(
          notificationsEnabled: true,
          requestPermissionIfNeeded: true,
        );
        _notify();
        return reminderEnabledMessage();
      case ReminderPermission.denied:
        _setFeedback(
          preferences: const ProfileFeedback.warning(reminderDeniedMessage),
        );
      case ReminderPermission.permanentlyDenied:
        _setFeedback(
          preferences: const ProfileFeedback.warning(
            reminderPermanentlyDeniedMessage,
          ),
        );
        showOpenSettings = true;
    }
    _notify();
    return null;
  }

  /// Programa el aviso diario; false si el sistema no lo aceptó.
  Future<bool> _tryScheduleReminder() async {
    try {
      await _reminders.scheduleDaily(
        hour: reminderHour,
        minute: reminderMinute,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _cancelReminder() async {
    try {
      await _reminders.cancel();
    } catch (_) {
      // Sin plugin no hay aviso programado que cancelar.
    }
  }

  /// El aviso no se pudo programar: el interruptor vuelve a apagado y se
  /// guarda así, para que al reabrir Perfil coincida con lo que se ve.
  Future<void> _revertReminder(UserPreferences previous) async {
    await _cancelReminder();
    await _patch(
      ProfileUpdate(
        preferences: previous.copyWith(notificationsEnabled: false),
      ),
    );
    _setFeedback(
      preferences: const ProfileFeedback.error(reminderScheduleFailedMessage),
    );
  }

  Future<void> openSystemSettings() => _reminders.openSystemSettings();

  /// O1: exige autenticar antes de activar; desactivar no la pide.
  Future<void> setBiometric(bool enabled) async {
    final current = profile;
    if (current == null || !biometricAvailable || updatingPreferences) return;
    _setFeedback(preferences: null);
    showBiometricSettings = false;
    if (enabled) {
      final result = await _biometrics.authenticate(
        reason: 'Confirma tu identidad para activar la biometría.',
      );
      if (result != BiometricResult.success) {
        final blocked = result == BiometricResult.blocked;
        showBiometricSettings = blocked;
        if (blocked) {
          biometricAvailability = await _readBiometricAvailability();
        }
        _setFeedback(
          preferences: ProfileFeedback.warning(
            blocked ? biometricBlockedMessage : biometricFailedMessage,
          ),
        );
        _notify();
        return;
      }
    }
    await _savePreferences(
      current.preferences.copyWith(biometricEnabled: enabled),
    );
  }

  Future<void> openBiometricSettings() => _biometrics.openSystemSettings();

  /// O1: antes de eliminar la cuenta, si la persona activó la biometría y el
  /// equipo la permite, el sistema confirma su identidad. Sin biometría (o
  /// bloqueada por el sistema) se confirma solo con el diálogo de la app.
  Future<bool> confirmSensitiveAction() async {
    final enabled = profile?.preferences.biometricEnabled ?? false;
    if (!enabled || !biometricAvailable) return true;
    final result = await _biometrics.authenticate(
      reason: 'Confirma tu identidad para eliminar tu cuenta.',
    );
    switch (result) {
      case BiometricResult.success:
      case BiometricResult.blocked:
        return true;
      case BiometricResult.failed:
        _setFeedback(
          data: const ProfileFeedback.warning(biometricDeleteFailedMessage),
        );
        _notify();
        return false;
    }
  }

  /// Exporta y comparte el JSON como archivo (O10).
  ///
  /// Devuelve el JSON solo cuando la vista debe mostrarlo en el diálogo de
  /// respaldo (el plugin falló); null si se compartió, si no hay exportación
  /// o si ya hay una exportación en curso.
  Future<String?> exportData({Rect? origin}) async {
    if (exporting) return null;
    exporting = true;
    sessionExpired = false;
    _setFeedback(data: null);
    _notify();
    try {
      final String json;
      try {
        json = await _repository.exportData();
      } on SessionExpiredException {
        sessionExpired = true;
        _setFeedback(data: const ProfileFeedback.error(sessionExpiredMessage));
        return null;
      } catch (_) {
        _setFeedback(
          data: const ProfileFeedback.error(exportUnavailableMessage),
        );
        return null;
      }
      try {
        await _sharer.shareJson(
          json: json,
          fileName: exportFileName(_clock()),
          origin: origin,
        );
        return null;
      } catch (_) {
        _setFeedback(
          data: const ProfileFeedback.warning(exportShareFailedMessage),
        );
        return json;
      }
    } finally {
      exporting = false;
      _notify();
    }
  }

  Future<void> logout({bool revokeRemote = true}) =>
      _logout.logout(revokeRemote: revokeRemote);

  /// Lo que confirmó el servidor en la última eliminación exitosa.
  AccountDeletionResult? deletionResult;

  /// Solo devuelve true cuando el servidor confirma la eliminación de los
  /// datos ([deletionResult] dice si la identidad quedó pendiente).
  Future<bool> deleteAccount() async {
    if (deleting) return false;
    sessionExpired = false;
    deletionResult = null;
    _setFeedback(data: null);
    deleting = true;
    _notify();
    try {
      deletionResult = await _repository.deleteAccount();
      return true;
    } on SessionExpiredException {
      sessionExpired = true;
      _setFeedback(data: const ProfileFeedback.error(sessionExpiredMessage));
      return false;
    } catch (_) {
      _setFeedback(
        data: const ProfileFeedback.error(deleteAccountFailedMessage),
      );
      return false;
    } finally {
      deleting = false;
      _notify();
    }
  }

  /// Sincroniza el token FCM sin romper la carga del perfil si falla.
  Future<void> _syncPush({
    required bool notificationsEnabled,
    bool requestPermissionIfNeeded = false,
  }) async {
    final service = _pushLifecycle;
    if (service == null) return;
    try {
      await service.syncForActiveSession(
        notificationsEnabled: notificationsEnabled,
        requestPermissionIfNeeded: requestPermissionIfNeeded,
      );
    } catch (_) {
      // El ciclo FCM es best-effort.
    }
  }

  /// Revoca el token FCM sin bloquear el cambio de preferencia.
  Future<void> _revokePush() async {
    final service = _pushLifecycle;
    if (service == null) return;
    try {
      await service.deactivateAndRevoke();
    } catch (_) {
      // El ciclo FCM es best-effort.
    }
  }

  static const Object _keep = Object();

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

enum _PatchResult { ok, failed, sessionExpired }
