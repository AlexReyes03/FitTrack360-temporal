import '../../../core/units/measurement_units.dart';
import '../data/workout_session.dart';
import 'workout_set.dart';

/// Resumen derivado de una sesión guardada: duración, volumen, series,
/// ejercicios (en orden de aparición, con su número de series), notas y la
/// ubicación capturada (zona manual o GPS aproximado).
class WorkoutSummary {
  final DateTime startedAt;

  /// Null mientras la sesión no tiene hora de fin; nunca es negativa.
  final Duration? duration;
  final double volumeKg;
  final int setCount;
  final List<String> exercises;
  final Map<String, int> setsPerExercise;
  final String? notes;

  /// Series de la sesión, para calcular el volumen en la unidad elegida.
  final List<WorkoutSet> sets;

  /// Zona manual o ubicación aproximada; null si no se capturó.
  final String? location;

  const WorkoutSummary({
    required this.startedAt,
    required this.duration,
    required this.volumeKg,
    required this.setCount,
    required this.exercises,
    required this.setsPerExercise,
    required this.notes,
    this.sets = const [],
    this.location,
  });

  /// Volumen en la unidad elegida con la regla de [MeasurementUnits.weightVolume]
  /// (peso mostrado de cada serie × reps), para que cuadre con las series.
  double volumeIn(MeasurementUnits units) =>
      units.weightVolume([for (final set in sets) (set.weightKg, set.reps)]);

  factory WorkoutSummary.of(WorkoutSession session) {
    final setsPerExercise = <String, int>{};
    var volume = 0.0;
    for (final set in session.sets) {
      volume += set.volumeKg;
      setsPerExercise.update(
        set.exerciseName,
        (count) => count + 1,
        ifAbsent: () => 1,
      );
    }
    return WorkoutSummary(
      startedAt: session.startedAt,
      duration: _durationOf(session),
      volumeKg: volume,
      setCount: session.sets.length,
      exercises: List.unmodifiable(setsPerExercise.keys),
      setsPerExercise: Map.unmodifiable(setsPerExercise),
      notes: session.notes,
      sets: List.unmodifiable(session.sets),
      location: _locationOf(session),
    );
  }

  static String? _locationOf(WorkoutSession session) {
    final value = session.location?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  /// Una duración nunca es negativa: si el fin quedó antes del inicio (dato
  /// inconsistente), se acota a cero.
  static Duration? _durationOf(WorkoutSession session) {
    final elapsed = session.endedAt?.difference(session.startedAt);
    if (elapsed == null) return null;
    return elapsed.isNegative ? Duration.zero : elapsed;
  }
}

/// Diferencias de la sesión actual contra la anterior (actual - anterior).
class WorkoutComparison {
  final DateTime previousStartedAt;

  /// Null si alguna de las dos sesiones no tiene duración.
  final Duration? durationDelta;
  final double volumeDeltaKg;
  final int setCountDelta;

  final WorkoutSummary current;
  final WorkoutSummary previous;

  const WorkoutComparison({
    required this.previousStartedAt,
    required this.durationDelta,
    required this.volumeDeltaKg,
    required this.setCountDelta,
    required this.current,
    required this.previous,
  });

  /// Diferencia de volumen en la unidad elegida: resta de los volúmenes tal
  /// como se muestran ([WorkoutSummary.volumeIn]).
  double volumeDeltaIn(MeasurementUnits units) => MeasurementUnits.roundTo(
    current.volumeIn(units) - previous.volumeIn(units),
    1,
  );

  factory WorkoutComparison.between(
    WorkoutSummary current,
    WorkoutSummary previous,
  ) {
    final currentDuration = current.duration;
    final previousDuration = previous.duration;
    return WorkoutComparison(
      previousStartedAt: previous.startedAt,
      durationDelta: currentDuration == null || previousDuration == null
          ? null
          : currentDuration - previousDuration,
      volumeDeltaKg: current.volumeKg - previous.volumeKg,
      setCountDelta: current.setCount - previous.setCount,
      current: current,
      previous: previous,
    );
  }
}

/// La sesión inmediatamente anterior a [current] en el orden total
/// `(startedAt desc, id desc)` del API, o null si no hay.
WorkoutSession? findPreviousSession(
  List<WorkoutSession> sessions,
  WorkoutSession current,
) {
  WorkoutSession? previous;
  for (final session in sessions) {
    if (session.id == current.id) continue;
    if (!_isEarlier(session, current)) continue;
    if (previous == null || _isLater(session, previous)) {
      previous = session;
    }
  }
  return previous;
}

bool _isEarlier(WorkoutSession a, WorkoutSession b) {
  if (a.startedAt.isBefore(b.startedAt)) return true;
  if (a.startedAt.isAfter(b.startedAt)) return false;
  return a.id.compareTo(b.id) < 0;
}

bool _isLater(WorkoutSession a, WorkoutSession b) {
  if (a.startedAt.isAfter(b.startedAt)) return true;
  if (a.startedAt.isBefore(b.startedAt)) return false;
  return a.id.compareTo(b.id) > 0;
}
