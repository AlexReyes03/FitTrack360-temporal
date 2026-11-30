import 'dart:convert';

import '../../../core/network/api_client.dart';
import '../../auth/data/auth_api.dart';
import '../domain/workout_not_found_exception.dart';
import '../domain/workout_session_draft.dart';
import 'workout_session.dart';

class WorkoutsApi {
  final ApiClient _client;

  WorkoutsApi(this._client);

  Future<List<WorkoutSession>> list() async {
    final response = await _client.get('/api/v1/workouts');
    if (response.statusCode != 200) {
      throw AuthApiException(apiErrorMessage(response));
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    if (body is! List) {
      throw const AuthApiException(apiNetworkErrorMessage);
    }
    return body
        .map((item) => WorkoutSession.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<WorkoutSession> getById(String id) async {
    final response = await _client.get(
      '/api/v1/workouts/${Uri.encodeComponent(id)}',
    );
    if (response.statusCode == 404) {
      throw const WorkoutNotFoundException();
    }
    if (response.statusCode != 200) {
      throw AuthApiException(apiErrorMessage(response));
    }
    return WorkoutSession.fromJson(
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
    );
  }

  /// Persiste el borrador; el mapeo al cuerpo vive en el dominio.
  Future<WorkoutSession> create(WorkoutSessionDraft draft) =>
      createWithPayload(draft.toCreateWorkoutPayload());

  /// Persiste un cuerpo ya armado (tracker live u otros flujos).
  Future<WorkoutSession> createWithPayload(Map<String, dynamic> payload) async {
    final response = await _client.post('/api/v1/workouts', body: payload);
    if (response.statusCode != 201) {
      throw AuthApiException(apiErrorMessage(response));
    }
    return WorkoutSession.fromJson(
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
    );
  }

  Future<WorkoutSession> update(String id, Map<String, dynamic> payload) async {
    final response = await _client.patch(
      '/api/v1/workouts/${Uri.encodeComponent(id)}',
      body: payload,
    );
    if (response.statusCode == 404) throw const WorkoutNotFoundException();
    if (response.statusCode != 200) {
      throw AuthApiException(apiErrorMessage(response));
    }
    return WorkoutSession.fromJson(
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
    );
  }

  Future<void> delete(String id) async {
    final response = await _client.delete(
      '/api/v1/workouts/${Uri.encodeComponent(id)}',
    );
    if (response.statusCode == 404) throw const WorkoutNotFoundException();
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw AuthApiException(apiErrorMessage(response));
    }
  }
}
