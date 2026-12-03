import '../data/workout_page.dart';
import '../data/workout_session.dart';

/// Contrato de acceso a las sesiones de entrenamiento del usuario.
abstract interface class WorkoutsRepository {
  Future<WorkoutSession> getById(String id);

  /// Las sesiones más recientes, acotadas a una página del máximo del API
  /// (AUD-07). Sirve para referencias del tracker, no para el historial.
  Future<List<WorkoutSession>> list();

  /// Una página del historial (`GET /workouts?page&pageSize`), de la más
  /// reciente a la más antigua.
  Future<WorkoutPage> fetchPage({required int page, required int pageSize});

  /// La sesión que empezó justo antes de [current], o null. Pide solo una
  /// sesión al API, sin listar el historial.
  Future<WorkoutSession?> findPrevious(WorkoutSession current);

  /// Persiste una sesion con el cuerpo ya armado para `POST /workouts`.
  Future<WorkoutSession> createWithPayload(Map<String, dynamic> payload);

  /// Elimina la sesión (`DELETE /workouts/:id`). Lanza
  /// `WorkoutNotFoundException` si ya no existe o es de otra persona.
  Future<void> delete(String id);
}
