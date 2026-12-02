import 'package:flutter/foundation.dart';

import '../../../core/async_state.dart';
import '../../../core/network/api_client.dart';
import '../domain/privacy_notice.dart';
import '../domain/privacy_repository.dart';

const privacyUnavailableMessage = 'No pudimos cargar el aviso de privacidad.';
const privacySessionExpiredMessage =
    'Tu sesión expiró. Inicia sesión de nuevo.';
const privacyConsentFailedMessage =
    'No se pudo registrar el consentimiento. Intenta de nuevo.';
const privacyConsentVersionMessage =
    'Esta versión de la app solo registra el consentimiento del aviso '
    '$supportedPrivacyNoticeVersion. Actualiza la app para aceptar la versión '
    'vigente.';

class PrivacyNoticeViewModel extends ChangeNotifier {
  PrivacyNoticeViewModel(this._repository, {this.userId});

  final PrivacyRepository _repository;
  final String? userId;

  AsyncState<PrivacyNotice> state = const AsyncLoading();
  ConsentReceipt? receipt;

  /// Consentimiento ya registrado en el servidor (solo con sesión).
  ConsentStatus? consentStatus;
  bool submitting = false;
  String? error;

  bool _disposed = false;

  PrivacyNotice? get notice => state.dataOrNull;

  bool get versionSupported => notice?.version == supportedPrivacyNoticeVersion;

  bool get canRegisterConsent => userId != null;

  /// La versión vigente ya estaba aceptada antes de abrir el aviso: se muestra
  /// en modo lectura y no se vuelve a pedir el consentimiento (#285).
  bool get alreadyAccepted =>
      canRegisterConsent &&
      receipt == null &&
      notice != null &&
      consentStatus?.acceptedVersion == notice!.version;

  DateTime? get acceptedAt =>
      alreadyAccepted ? consentStatus?.acceptedAt : null;

  bool get canAcceptConsent =>
      canRegisterConsent &&
      notice != null &&
      versionSupported &&
      receipt == null &&
      !alreadyAccepted &&
      !submitting;

  String errorMessage(Object error) => error is SessionExpiredException
      ? privacySessionExpiredMessage
      : privacyUnavailableMessage;

  Future<void> load() async {
    state = const AsyncLoading();
    error = null;
    _notify();
    final status = canRegisterConsent
        ? _loadConsentStatus()
        : Future<ConsentStatus?>.value();
    try {
      final notice = await _repository.fetchNotice();
      consentStatus = await status;
      state = notice.isEmpty ? AsyncEmpty<PrivacyNotice>() : AsyncData(notice);
    } catch (failure, stackTrace) {
      error = errorMessage(failure);
      state = AsyncError(failure, stackTrace);
    }
    _notify();
  }

  /// Si la consulta falla, el aviso sigue mostrando el formulario de
  /// aceptación como antes: no es un error que deba ver el usuario.
  Future<ConsentStatus?> _loadConsentStatus() async {
    try {
      return await _repository.fetchConsentStatus();
    } catch (_) {
      return null;
    }
  }

  Future<void> acceptConsent() async {
    final current = notice;
    final consentUserId = userId;
    if (current == null || consentUserId == null || !canAcceptConsent) return;
    submitting = true;
    error = null;
    _notify();
    try {
      receipt = await _repository.registerConsent(
        userId: consentUserId,
        version: current.version,
      );
    } on SessionExpiredException {
      error = privacySessionExpiredMessage;
    } catch (_) {
      error = privacyConsentFailedMessage;
    } finally {
      submitting = false;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
