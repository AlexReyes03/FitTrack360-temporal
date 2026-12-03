import 'package:local_auth/local_auth.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

import 'biometric_service.dart';

/// Adaptador mínimo sobre `local_auth`, para probar [LocalBiometricService]
/// con dobles.
abstract class AuthPlugin {
  Future<bool> canCheckBiometrics();
  Future<bool> hasEnrolledBiometrics();

  /// Lanza [LocalAuthException] si el sistema no puede autenticar.
  Future<bool> authenticate({
    required String reason,
    required bool biometricOnly,
  });

  Future<bool> openSettings();
}

/// Biometría O1 con `local_auth`. El sistema hace la verificación y la app
/// solo recibe éxito o fallo; ningún dato biométrico sale del dispositivo.
class LocalBiometricService implements BiometricService {
  LocalBiometricService({AuthPlugin? plugin})
    : _plugin = plugin ?? LocalAuthPlugin();

  final AuthPlugin _plugin;

  /// Códigos que significan «ya no se puede usar desde la app»: en iOS,
  /// negar Face ID a la app llega como `noBiometricHardware`.
  static const _blockedCodes = {
    LocalAuthExceptionCode.noBiometricHardware,
    LocalAuthExceptionCode.noBiometricsEnrolled,
    LocalAuthExceptionCode.noCredentialsSet,
    LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable,
  };

  @override
  Future<BiometricAvailability> availability() async {
    try {
      if (!await _plugin.canCheckBiometrics()) {
        return BiometricAvailability.unsupported;
      }
      return await _plugin.hasEnrolledBiometrics()
          ? BiometricAvailability.available
          : BiometricAvailability.needsSetup;
    } catch (_) {
      return BiometricAvailability.unsupported;
    }
  }

  @override
  Future<BiometricResult> authenticate({required String reason}) async {
    try {
      final ok = await _plugin.authenticate(
        reason: reason,
        biometricOnly: true,
      );
      return ok ? BiometricResult.success : BiometricResult.failed;
    } on LocalAuthException catch (error) {
      return _blockedCodes.contains(error.code)
          ? BiometricResult.blocked
          : BiometricResult.failed;
    } catch (_) {
      // Cancelación, bloqueo por intentos o plugin ausente: no autenticado.
      return BiometricResult.failed;
    }
  }

  @override
  Future<void> openSystemSettings() async {
    try {
      await _plugin.openSettings();
    } catch (_) {
      // Sin plugin no hay ajustes que abrir; el texto ya explica qué hacer.
    }
  }
}

/// Implementación real del adaptador.
class LocalAuthPlugin implements AuthPlugin {
  LocalAuthPlugin([LocalAuthentication? auth])
    : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<bool> canCheckBiometrics() => _auth.canCheckBiometrics;

  @override
  Future<bool> hasEnrolledBiometrics() async =>
      (await _auth.getAvailableBiometrics()).isNotEmpty;

  @override
  Future<bool> authenticate({
    required String reason,
    required bool biometricOnly,
  }) =>
      _auth.authenticate(localizedReason: reason, biometricOnly: biometricOnly);

  @override
  Future<bool> openSettings() => ph.openAppSettings();
}
