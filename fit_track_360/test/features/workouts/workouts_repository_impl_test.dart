import 'package:fit_track_360/core/network/api_client.dart';
import 'package:fit_track_360/features/workouts/data/workouts_api.dart';
import 'package:fit_track_360/features/workouts/data/workouts_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fake_workouts_repository.dart';

void main() {
  test('findPrevious envía to exacto y toId, sin restar 1 ms', () async {
    final startedAt = DateTime.utc(2026, 11, 4, 10, 30);
    Uri? requested;
    final client = MockClient((request) async {
      requested = request.url;
      return http.Response(
        '{"items":[],"total":0,"page":1,"pageSize":1}',
        200,
        headers: const {'content-type': 'application/json'},
      );
    });
    final repository = ApiWorkoutsRepository(
      WorkoutsApi(ApiClient(storage: FakeSessionStorage(), httpClient: client)),
    );

    final previous = await repository.findPrevious(
      fakeSession(id: 'session-42', startedAt: startedAt),
    );

    expect(previous, isNull);
    expect(requested, isNotNull);
    expect(
      requested!.queryParameters['to'],
      startedAt.toUtc().toIso8601String(),
    );
    expect(requested!.queryParameters['toId'], 'session-42');
    expect(requested!.queryParameters['pageSize'], '1');
  });

  test('fetchPage no envía toId sin to', () async {
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      return http.Response('{"items":[],"total":0}', 200);
    });
    final api = WorkoutsApi(
      ApiClient(storage: FakeSessionStorage(), httpClient: client),
    );

    await expectLater(api.fetchPage(toId: 'session-42'), throwsArgumentError);
    expect(calls, 0);
  });
}
