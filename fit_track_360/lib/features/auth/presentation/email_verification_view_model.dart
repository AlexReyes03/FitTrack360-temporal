import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/firebase_auth_service.dart';
import '../data/verification_email_send_log.dart';
import '../domain/auth_messages.dart';
import '../domain/email_verification.dart';
import 'auth_error_messages.dart';

/// Espera entre reenvíos del correo de verificación. Firebase limita los
/// envíos por cuenta; la espera evita el error `too-many-requests`.
const emailVerificationResendCooldown = Duration(seconds: 60);

/// ViewModel de «Verifica tu correo» (AUD-02).
///
/// - [confirmVerified]: «Ya lo verifiqué». Recarga el usuario, fuerza un ID
///   token nuevo y crea el perfil pendiente o resuelve la sesión.
/// - [resend]: «Reenviar correo», con espera de [resendCooldown]. La hora
///   del último envío se guarda ([VerificationEmailSendLog]) para que la
///   espera siga al cerrar y volver a abrir la app (QA-11).
/// - [useAnotherAccount]: «Usar otra cuenta», cierra la sesión.
class EmailVerificationViewModel extends ChangeNotifier {
  /// [repository] se resuelve de forma perezosa: sin inyección se usa
  /// [FirebaseAuthService] (las pruebas no inicializan Firebase).
  EmailVerificationViewModel({
    EmailVerificationRepository? repository,
    bool emailJustSent = false,
    this.resendCooldown = emailVerificationResendCooldown,
    VerificationEmailSendLog? sendLog,
    DateTime Function()? clock,
  }) : _injected = repository,
       _emailJustSent = emailJustSent,
       _sendLog = sendLog ?? SecureVerificationEmailSendLog(),
       _clock = clock ?? DateTime.now {
    if (emailJustSent) {
      _startCooldown(resendCooldown);
      _recordSent();
    } else {
      unawaited(_restoreCooldown());
    }
  }

  final EmailVerificationRepository? _injected;
  late final EmailVerificationRepository _repository =
      _injected ?? FirebaseAuthService();
  final Duration resendCooldown;
  final VerificationEmailSendLog _sendLog;
  final DateTime Function() _clock;

  bool _emailJustSent;
  bool _checking = false;
  bool _resending = false;
  bool _leaving = false;
  bool _completed = false;
  bool _signedOut = false;
  String? _errorMessage;
  int _resendSecondsLeft = 0;
  Timer? _cooldownTimer;
  bool _disposed = false;

  /// Correo de la sesión actual, si lo hay.
  String? get email => _repository.pendingEmail;

  /// Texto principal: recién enviado (registro/reenvío) o pendiente (login).
  String get instructions => _emailJustSent
      ? AuthMessages.verifyEmailSentTo(email)
      : AuthMessages.verifyEmailPendingFor(email);

  bool get isChecking => _checking;
  bool get isResending => _resending;
  bool get isLeaving => _leaving;
  bool get isBusy => _checking || _resending || _leaving;

  /// El correo está verificado y la sesión de Nest quedó lista.
  bool get completed => _completed;

  /// Se cerró la sesión con «Usar otra cuenta».
  bool get signedOut => _signedOut;

  /// Mensaje bajo «Ya lo verifiqué», o `null`.
  String? get errorMessage => _errorMessage;

  /// Segundos que faltan para poder reenviar (0 = disponible).
  int get resendSecondsLeft => _resendSecondsLeft;
  bool get canResend => _resendSecondsLeft == 0 && !isBusy;

  Future<bool> confirmVerified() async {
    if (isBusy) return false;
    _checking = true;
    _errorMessage = null;
    _notify();
    try {
      final verified = await _repository.refreshVerification();
      if (!verified) {
        _errorMessage = AuthMessages.emailNotVerifiedYet;
        return false;
      }
      await _repository.completeSignIn();
      _completed = true;
      return true;
    } catch (error) {
      _errorMessage = describeAuthError(error, AuthFlow.login);
      return false;
    } finally {
      _checking = false;
      _notify();
    }
  }

  /// Devuelve `true` si se envió (la vista muestra el aviso).
  Future<bool> resend() async {
    if (!canResend) return false;
    _resending = true;
    _errorMessage = null;
    _notify();
    try {
      await _repository.sendVerificationEmail();
      _emailJustSent = true;
      return true;
    } catch (error) {
      final message = describeAuthError(error, AuthFlow.login);
      _errorMessage = message == AuthMessages.loginGeneric
          ? AuthMessages.verifyEmailResendGeneric
          : message;
      return false;
    } finally {
      _resending = false;
      // También tras un fallo: reintentar de inmediato solo empeora el límite.
      _startCooldown(resendCooldown);
      _recordSent();
      _notify();
    }
  }

  Future<void> useAnotherAccount() async {
    if (isBusy) return;
    _leaving = true;
    _notify();
    try {
      await _repository.useAnotherAccount();
    } catch (_) {
      // La sesión local se cierra en `logout` aunque falle el servidor.
    } finally {
      _leaving = false;
      _signedOut = true;
      _notify();
    }
  }

  /// Guarda la hora del envío para respetar la espera tras relanzar.
  void _recordSent() {
    final email = this.email;
    if (email == null) return;
    unawaited(_sendLog.recordSent(email, _clock()));
  }

  /// Al abrir la pantalla sin un envío nuevo (login o app relanzada), sigue
  /// la espera que quedó pendiente del último envío.
  Future<void> _restoreCooldown() async {
    final email = this.email;
    if (email == null) return;
    final DateTime? lastSent;
    try {
      lastSent = await _sendLog.lastSentAt(email);
    } catch (_) {
      return;
    }
    if (lastSent == null || _disposed || _resendSecondsLeft > 0) return;
    final remaining = resendCooldown - _clock().difference(lastSent);
    if (remaining <= Duration.zero) return;
    _startCooldown(remaining);
    _notify();
  }

  void _startCooldown(Duration duration) {
    _cooldownTimer?.cancel();
    // Redondea hacia arriba: con 39.5 s restantes se muestran 40.
    _resendSecondsLeft = (duration.inMilliseconds / 1000).ceil();
    if (_resendSecondsLeft <= 0) return;
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      _resendSecondsLeft = _resendSecondsLeft > 0 ? _resendSecondsLeft - 1 : 0;
      if (_resendSecondsLeft == 0) timer.cancel();
      _notify();
    });
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _cooldownTimer?.cancel();
    super.dispose();
  }
}
