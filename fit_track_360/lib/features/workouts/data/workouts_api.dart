import 'dart:convert';

import '../../../core/network/api_client.dart';
import '../../auth/data/auth_api.dart';
import '../domain/workout_not_found_exception.dart';
import '../domain/workout_session_draft.dart';
import 'workout_page.dart';
import 'workout_session.dart';

class WorkoutsApi {
  final ApiClient _client;

  WorkoutsApi(this._client);

  /// Tamaño de página por defecto del historial (igual que `exercises`).
  static const int defaultPageSize = 20;

  /// Máximo que acepta el API; más responde 400.
  static const int maxPageSize = 100;

  static const String collectionPath = '/api/v1/workouts';

  /// Una página del historial, de la más reciente a la más antigua. [to] y
  /// [toId] forman el cursor exclusivo `(startedAt, id)`: devuelve la sesión
  /// inmediatamente anterior, sin restar 1 ms al timestamp.
  Future<WorkoutPage> fetchPage({
    int page = 1,
    int pageSize = defaultPageSize,
    DateTime? to,
    String? toId,
  }) async {
    if (toId != null && to == null) {
      throw ArgumentError('toId requiere to');
    }
    final query = Uri(
      queryParameters: {
        'page': '$page',
        'pageSize': '$pageSize',
        if (to != null) 'to': to.toUtc().toIso8601String(),
        'toId': ?toId,
      },
    ).query;
    final response = await _client.get('$collectionPath?$query');
    if (response.statusCode != 200) {
      throw AuthApiException(apiErrorMessage(response));
    }
    try {
      return WorkoutPage.fromJson(
        jsonDecode(utf8.decode(response.bodyBytes)),
        page: page,
        pageSize: pageSize,
      );
    } on FormatException {
      throw const AuthApiException(apiNetworkErrorMessage);
    }
  }

  /// Las sesiones más recientes, acotadas a una página de [maxPageSize]
  /// (AUD-07): ya no se descarga el historial completo.
  Future<List<WorkoutSession>> list() async =>
      (await fetchPage(pageSize: maxPageSize)).items;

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
