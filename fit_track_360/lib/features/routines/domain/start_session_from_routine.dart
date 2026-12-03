import '../../workouts/domain/workout_session_draft.dart';
import 'routine.dart';

/// Aviso de una rutina sin ejercicios. La app todavía no edita rutinas, así
/// que no pide agregar ejercicios: solo explica por qué no se puede iniciar
/// (QA-13, H-10).
const emptyRoutineMessage =
    'Esta rutina no tiene ejercicios, así que no se puede iniciar. Elige otra '
    'rutina o inicia un entrenamiento desde Entrenamientos.';

/// Error de dominio: una rutina sin ejercicios no inicia sesión.
class EmptyRoutineException implements Exception {
  final String message = emptyRoutineMessage;

  @override
  String toString() => message;
}

/// Caso de uso puro: convierte una rutina en el borrador de una sesión.
class StartSessionFromRoutine {
  final DateTime Function() _clock;

  StartSessionFromRoutine({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static bool canStart(Routine routine) => !routine.isEmpty;

  WorkoutSessionDraft call(Routine routine) {
    if (!canStart(routine)) throw EmptyRoutineException();

    final ordered = [...routine.exercises]
      ..sort((a, b) => a.position.compareTo(b.position));

    return WorkoutSessionDraft(
      routineId: routine.id,
      routineName: routine.name,
      startedAt: _clock(),
      notes: routine.notes,
      exercises: [
        for (final item in ordered)
          PlannedExercise(
            exerciseId: item.exerciseId,
            exerciseName: item.exerciseName,
            position: item.position,
            targetSets: item.targetSets,
            targetReps: item.targetReps,
          ),
      ],
    );
  }
}
