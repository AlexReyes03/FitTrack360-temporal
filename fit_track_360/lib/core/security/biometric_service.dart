/// Si el dispositivo puede usar biometría con FitTrack360 (O1).
enum BiometricAvailability {
  /// Hay huella o rostro registrado y la app puede usarlo.
  available,

  /// El equipo tiene el sensor, pero no hay biometría registrada o (en iOS)
  /// la persona negó Face ID a FitTrack360. Se explica y se ofrece abrir los
  /// ajustes.
  needsSetup,

  /// Sin sensor biométrico: la opción se oculta y se confirma como siempre.
  unsupported,
}

/// Resultado de pedir la biometría (O1, tres estados).
enum BiometricResult {
  /// El sistema confirmó la identidad.
  success,

  /// Se canceló o no coincidió; se puede volver a intentar.
  failed,

  /// El sistema ya no permite usarla (Face ID negado a la app, biometría
  /// borrada o sensor no disponible). Solo se activa desde los ajustes.
  blocked,
}

/// Desbloqueo o confirmación con huella o rostro (O1).
///
/// Ningún dato biométrico sale del dispositivo: la app solo recibe éxito o
/// fallo del sistema. La implementación con `local_auth` vive en
/// `local_biometric_service.dart`.
abstract class BiometricService {
  Future<BiometricAvailability> availability();

  /// Muestra el diálogo del sistema con [reason]. Nunca lanza.
  Future<BiometricResult> authenticate({required String reason});

  /// Abre los ajustes de la app en el sistema (Face ID en iOS).
  Future<void> openSystemSettings();
}
