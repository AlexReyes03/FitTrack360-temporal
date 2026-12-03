/// Resultado aproximado de GPS para P2 (sin exigir fine location).
class TrackerGpsFix {
  const TrackerGpsFix({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;

  /// Texto corto para guardar en `location` del API.
  String get label =>
      '${latitude.toStringAsFixed(4)}, ${longitude.toStringAsFixed(4)}';
}

/// Estado del acceso a la ubicación antes de pedirla (P2).
///
/// Decide si se muestra la pantalla previa: solo con [needsPrompt] el
/// sistema mostraría su diálogo.
enum TrackerLocationAccess {
  granted,
  needsPrompt,
  permanentlyDenied,
  serviceDisabled,
}

/// Por qué no se obtuvo la ubicación (regla 3 y 5 de la sección 4.2).
enum TrackerLocationIssue {
  /// El GPS o los servicios de ubicación están apagados en el sistema.
  serviceDisabled,

  /// Se negó el permiso; el sistema puede volver a preguntar.
  denied,

  /// Se negó y el sistema ya no pregunta: solo desde los ajustes.
  permanentlyDenied,

  /// Con permiso, pero no hubo posición a tiempo (sin señal, error).
  unavailable,
}

/// Resultado de [TrackerLocationProvider.getApproximateLocation]: una
/// posición o el motivo por el que no la hay.
class TrackerLocationResult {
  const TrackerLocationResult.found(TrackerGpsFix this.fix) : issue = null;
  const TrackerLocationResult.failed(TrackerLocationIssue this.issue)
    : fix = null;

  final TrackerGpsFix? fix;
  final TrackerLocationIssue? issue;
}

/// Abstracción de ubicación para probar los tres estados y la degradación de
/// P2 sin el plugin.
abstract class TrackerLocationProvider {
  /// Estado actual, sin mostrar diálogos del sistema.
  Future<TrackerLocationAccess> checkAccess();

  /// Pide el permiso si hace falta y obtiene una posición aproximada.
  Future<TrackerLocationResult> getApproximateLocation();

  /// Abre los ajustes de la app (permiso denegado permanentemente).
  Future<bool> openAppSettings();

  /// Abre los ajustes de ubicación del sistema (GPS apagado).
  Future<bool> openLocationSettings();
}
