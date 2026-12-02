import '../domain/workout_summary.dart';
import '../domain/workouts_repository.dart';
import 'workout_page.dart';
import 'workout_session.dart';
import 'workouts_api.dart';

/// Implementación de [WorkoutsRepository] sobre el API REST.
class ApiWorkoutsRepository implements WorkoutsRepository {
  final WorkoutsApi _api;

  ApiWorkoutsRepository(this._api);

  @override
  Future<WorkoutSession> getById(String id) => _api.getById(id);

  @override
  Future<List<WorkoutSession>> list() => _api.list();

  @override
  Future<WorkoutPage> fetchPage({required int page, required int pageSize}) =>
      _api.fetchPage(page: page, pageSize: pageSize);

  /// `to` es inclusivo: se resta 1 ms para excluir a [current]. El filtro del
  /// dominio también cubre un API anterior a AUD-07 que ignore `to`.
  @override
  Future<WorkoutSession?> findPrevious(WorkoutSession current) async {
    final page = await _api.fetchPage(
      pageSize: 1,
      to: current.startedAt.subtract(const Duration(milliseconds: 1)),
    );
    return findPreviousSession(page.items, current);
  }

  @override
  Future<WorkoutSession> createWithPayload(Map<String, dynamic> payload) =>
      _api.createWithPayload(payload);

  @override
  Future<void> delete(String id) => _api.delete(id);
}
