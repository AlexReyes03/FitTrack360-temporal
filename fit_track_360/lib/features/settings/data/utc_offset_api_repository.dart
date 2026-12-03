import '../../../core/network/api_client.dart';
import '../../auth/data/auth_api.dart' show AuthApiException, apiErrorMessage;
import '../domain/utc_offset_repository.dart';

/// [UtcOffsetRepository] sobre `PATCH /api/v1/users/me`. Solo envía el
/// desfase para no pisar otras preferencias.
class UtcOffsetApiRepository implements UtcOffsetRepository {
  UtcOffsetApiRepository(this._client);

  final ApiClient _client;

  @override
  Future<void> saveUtcOffset(int utcOffsetMinutes) async {
    final response = await _client.patch(
      '/api/v1/users/me',
      body: {
        'preferences': {'utcOffsetMinutes': utcOffsetMinutes},
      },
    );
    if (response.statusCode != 200) {
      throw AuthApiException(apiErrorMessage(response));
    }
  }
}
