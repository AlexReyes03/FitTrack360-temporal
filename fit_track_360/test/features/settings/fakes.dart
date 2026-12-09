import 'dart:async';
import 'dart:ui' show Rect;

import 'package:fit_track_360/core/network/connectivity_service.dart';
import 'package:fit_track_360/core/notifications/reminder_service.dart';
import 'package:fit_track_360/core/security/biometric_service.dart';
import 'package:fit_track_360/core/session_storage.dart';
import 'package:fit_track_360/features/notifications/data/push_device_lifecycle_service.dart';
import 'package:fit_track_360/features/settings/domain/export_sharer.dart';
import 'package:fit_track_360/features/settings/domain/privacy_notice.dart';
import 'package:fit_track_360/features/settings/domain/privacy_repository.dart';
import 'package:fit_track_360/features/settings/domain/profile_repository.dart';
import 'package:fit_track_360/features/settings/domain/user_profile.dart';

const sampleGoals = NutritionGoals(
  dailyCalorieGoal: 2000,
  proteinGoalG: 150,
  carbsGoalG: 250,
  fatGoalG: 65,
);

const samplePreferences = UserPreferences(
  weightUnit: WeightUnit.kg,
  distanceUnit: DistanceUnit.km,
  restSeconds: 90,
  notificationsEnabled: false,
  biometricEnabled: false,
);

const sampleProfile = UserProfile(
  id: '1',
  email: 'ana@test.com',
  username: 'ana',
  displayName: 'Ana',
  goals: sampleGoals,
  preferences: samplePreferences,
);

UserProfile sampleProfileWithNotifications(bool enabled) => UserProfile(
  id: sampleProfile.id,
  email: sampleProfile.email,
  username: sampleProfile.username,
  displayName: sampleProfile.displayName,
  goals: sampleProfile.goals,
  preferences: samplePreferences.copyWith(notificationsEnabled: enabled),
);

Map<String, dynamic> sampleProfileJson() => {
  'id': '1',
  'email': 'ana@test.com',
  'username': 'ana',
  'displayName': 'Ana',
  'goals': sampleGoals.toJson(),
  'preferences': samplePreferences.toJson(),
  'workoutCount': 3,
};

/// Repositorio en memoria: aplica el PATCH y lo devuelve en el siguiente GET.
/// Como el API, `workoutCount` solo viaja en el GET (null = API sin el campo).
class FakeProfileRepository implements ProfileRepository {
  FakeProfileRepository({UserProfile? profile, this.workouts = 3})
    : profile = profile ?? sampleProfile;

  UserProfile? profile;
  int? workouts;
  Object? fetchError;
  Object? updateError;
  Object? exportError;
  Object? deleteError;
  String? exportJson;
  Future<void>? deleteGate;
  final updates = <ProfileUpdate>[];
  int fetchCalls = 0;
  int exportCalls = 0;
  int deleteCalls = 0;

  /// Resultado del DELETE: 204 (completo) o 202 (identidad pendiente, QA-06).
  AccountDeletionResult deleteResult = AccountDeletionResult.completed;

  /// Si no es null, el PATCH / la exportación esperan a que se complete, para
  /// observar los estados intermedios.
  Completer<void>? updateGate;
  Completer<void>? exportGate;

  @override
  Future<UserProfile?> fetchProfile() async {
    fetchCalls++;
    if (fetchError != null) throw fetchError!;
    final current = profile;
    if (current == null) return null;
    return UserProfile(
      id: current.id,
      email: current.email,
      username: current.username,
      displayName: current.displayName,
      goals: current.goals,
      preferences: current.preferences,
      workoutCount: workouts,
    );
  }

  @override
  Future<UserProfile> updateProfile(ProfileUpdate update) async {
    updates.add(update);
    if (updateGate != null) await updateGate!.future;
    if (updateError != null) throw updateError!;
    final current = profile!;
    profile = UserProfile(
      id: current.id,
      email: current.email,
      username: current.username,
      displayName: update.displayName ?? current.displayName,
      goals: update.goals ?? current.goals,
      preferences: update.preferences ?? current.preferences,
    );
    return profile!;
  }

  @override
  Future<String> exportData() async {
    exportCalls++;
    if (exportGate != null) await exportGate!.future;
    if (exportError != null) throw exportError!;
    if (exportJson == null) throw const ExportUnavailableException();
    return exportJson!;
  }

  @override
  Future<AccountDeletionResult> deleteAccount() async {
    deleteCalls++;
    if (deleteGate != null) await deleteGate;
    if (deleteError != null) throw deleteError!;
    return deleteResult;
  }
}

final samplePrivacyNotice = PrivacyNotice(
  version: supportedPrivacyNoticeVersion,
  date: DateTime(2026, 11, 16),
  sections: const [
    PrivacyNoticeSection(
      title: 'Cuenta',
      text: 'Firebase Auth gestiona el acceso a la cuenta.',
    ),
    PrivacyNoticeSection(
      title: 'Salud',
      text: 'No sustituye la atención médica ni nutricional.',
    ),
  ],
);

class FakePrivacyRepository implements PrivacyRepository {
  FakePrivacyRepository({
    PrivacyNotice? notice,
    this.noticeError,
    this.consentError,
    this.consentStatus,
    this.consentStatusError,
  }) : notice = notice ?? samplePrivacyNotice;

  PrivacyNotice? notice;
  Object? noticeError;
  Object? consentError;

  /// Consentimiento ya registrado; null si el servidor no lo informa.
  ConsentStatus? consentStatus;
  Object? consentStatusError;
  int consentStatusCalls = 0;
  Future<void>? noticeGate;
  Future<void>? consentGate;
  final consents = <({String userId, String version})>[];
  int noticeCalls = 0;

  @override
  Future<PrivacyNotice> fetchNotice() async {
    noticeCalls++;
    if (noticeGate != null) await noticeGate;
    if (noticeError != null) throw noticeError!;
    return notice!;
  }

  @override
  Future<ConsentReceipt> registerConsent({
    required String userId,
    required String version,
  }) async {
    consents.add((userId: userId, version: version));
    if (consentGate != null) await consentGate;
    if (consentError != null) throw consentError!;
    return ConsentReceipt(version: version);
  }

  @override
  Future<ConsentStatus?> fetchConsentStatus() async {
    consentStatusCalls++;
    if (consentStatusError != null) throw consentStatusError!;
    return consentStatus;
  }
}

/// Hoja de compartir simulada: registra lo compartido o falla a voluntad.
class FakeExportSharer implements ExportSharer {
  FakeExportSharer({this.error});

  Object? error;
  final shared = <({String json, String fileName, Rect? origin})>[];

  @override
  Future<void> shareJson({
    required String json,
    required String fileName,
    Rect? origin,
  }) async {
    if (error != null) throw error!;
    shared.add((json: json, fileName: fileName, origin: origin));
  }
}

class FakeReminderService implements ReminderService {
  FakeReminderService({
    this.supported = true,
    this.permission = ReminderPermission.granted,
    ReminderPermission? status,
  }) : status = status ?? permission;

  bool supported;
  ReminderPermission permission;

  /// Estado que devuelve [checkPermission] (sin preguntar).
  ReminderPermission status;
  int checks = 0;
  int requests = 0;
  int scheduled = 0;
  int cancelled = 0;
  int settingsOpened = 0;

  /// Si no es null, [scheduleDaily] falla con este error (p. ej. el plugin
  /// no pudo programar el aviso).
  Object? scheduleError;

  /// true mientras haya un aviso diario programado.
  bool isScheduled = false;

  @override
  Future<bool> isSupported() async => supported;

  @override
  Future<ReminderPermission> checkPermission() async {
    checks++;
    return status;
  }

  @override
  Future<ReminderPermission> requestPermission() async {
    requests++;
    status = permission;
    return permission;
  }

  @override
  Future<void> scheduleDaily({required int hour, required int minute}) async {
    scheduled++;
    if (scheduleError != null) throw scheduleError!;
    isScheduled = true;
  }

  @override
  Future<void> cancel() async {
    cancelled++;
    isScheduled = false;
  }

  @override
  Future<void> openSystemSettings() async => settingsOpened++;
}

class FakeBiometricService implements BiometricService {
  FakeBiometricService({
    bool available = true,
    bool succeeds = true,
    BiometricAvailability? availability,
    BiometricResult? result,
  }) : state =
           availability ??
           (available
               ? BiometricAvailability.available
               : BiometricAvailability.unsupported),
       result =
           result ??
           (succeeds ? BiometricResult.success : BiometricResult.failed);

  BiometricAvailability state;
  BiometricResult result;
  int attempts = 0;
  int settingsOpened = 0;
  final reasons = <String>[];

  @override
  Future<BiometricAvailability> availability() async => state;

  @override
  Future<BiometricResult> authenticate({required String reason}) async {
    attempts++;
    reasons.add(reason);
    return result;
  }

  @override
  Future<void> openSystemSettings() async => settingsOpened++;
}

class FakeSessionStorage implements SessionStorage {
  String? accessToken = 'access';
  String? refreshToken = 'refresh';

  @override
  Future<String?> readAccessToken({bool forceRefresh = false}) async =>
      accessToken;

  @override
  Future<String?> readRefreshToken() async => refreshToken;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    this.accessToken = accessToken;
    this.refreshToken = refreshToken;
  }

  @override
  Future<void> clear() async {
    accessToken = null;
    refreshToken = null;
  }
}

class FakePushDeviceLifecycle implements PushDeviceLifecycle {
  final syncCalls =
      <({bool notificationsEnabled, bool requestPermissionIfNeeded})>[];
  int revokeCalls = 0;
  int disposeCalls = 0;
  Object? syncError;
  Object? revokeError;

  @override
  Future<void> syncForActiveSession({
    required bool notificationsEnabled,
    bool requestPermissionIfNeeded = false,
  }) async {
    if (syncError != null) throw syncError!;
    syncCalls.add((
      notificationsEnabled: notificationsEnabled,
      requestPermissionIfNeeded: requestPermissionIfNeeded,
    ));
  }

  @override
  Future<void> deactivateAndRevoke() async {
    revokeCalls++;
    if (revokeError != null) throw revokeError!;
  }

  @override
  Future<void> dispose() async {
    disposeCalls++;
  }
}

class FakeConnectivityService implements ConnectivityService {
  FakeConnectivityService({this.online = true});

  bool online;
  final _controller = StreamController<bool>.broadcast();

  /// Simula un cambio de red: actualiza [online] y lo emite.
  void emit(bool value) {
    online = value;
    _controller.add(value);
  }

  @override
  Stream<bool> get onStatusChange => _controller.stream;

  @override
  Future<bool> isOnline() async => online;
}
