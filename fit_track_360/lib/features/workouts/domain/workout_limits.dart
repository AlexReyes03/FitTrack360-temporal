/// Cotas de captura de entrenamientos, iguales a las del API
/// (`fit_track_api/src/common/validation/training-limits.ts`, AUD-08).
///
/// La app valida con estos máximos antes de enviar para mostrar el error en
/// el campo, en lugar del error genérico del servidor.
abstract final class WorkoutLimits {
  /// Peso por serie en kg. En lb se compara ya convertido a kg, que es
  /// exactamente el valor que se envía.
  static const double maxWeightKg = 1000;
  static const int maxReps = 1000;

  /// Series por sesión: ejercicios × series de la rutina más grande.
  static const int maxSets = 10000;

  /// Error al intentar pasar de [maxSets] en una sesión.
  static const String maxSetsError = 'Máximo 10,000 series por sesión.';

  static const int maxNotesLength = 1000;
  static const int maxLocationLength = 120;

  /// Error de notas demasiado largas.
  static const String notesTooLongError =
      'Las notas pueden tener hasta 1,000 caracteres.';

  /// Error de las notas o null si caben. Cuenta puntos de código, como el
  /// API: un emoji compuesto ocupa varios aunque se vea como uno.
  static String? notesError(String notes) =>
      notes.trim().runes.length > maxNotesLength ? notesTooLongError : null;
}
