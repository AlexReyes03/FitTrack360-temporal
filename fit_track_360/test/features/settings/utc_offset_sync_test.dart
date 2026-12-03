import 'dart:async';
import 'dart:convert';

import 'package:fit_track_360/core/network/api_client.dart';
import 'package:fit_track_360/features/auth/data/auth_api.dart';
import 'package:fit_track_360/features/settings/data/utc_offset_api_repository.dart';
import 'package:fit_track_360/features/settings/domain/utc_offset_repository.dart';
import 'package:fit_track_360/features/settings/domain/utc_offset_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fakes.dart' show FakeSessionStorage;

/// Fecha local con un desfase fijo: `DateTime` no deja fijar la zona en
/// pruebas, así que se simula el `timeZoneOffset` del dispositivo.
class _ZonedNow implements DateTime {
  _ZonedNow(this.offset);

  Duration offset;

  @override
  Duration get timeZoneOffset => offset;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRepository implements UtcOffsetRepository {
  final saved = <int>[];
  Object? error;
  Completer<void>? gate;

  @override
  Future<void> saveUtcOffset(int utcOffsetMinutes) async {
    saved.add(utcOffsetMinutes);
    final pending = gate;
    if (pending != null) await pending.future;
    if (error != null) throw error!;
  }
}

void main() {
  group('UtcOffsetSync (AUD-10, A-13)', () {
    late _FakeRepository repository;
    late _ZonedNow now;
    late UtcOffsetSync sync;

    setUp(() {
      repository = _FakeRepository();
      now = _ZonedNow(const Duration(hours: -6));
      sync = UtcOffsetSync(repository: repository, now: () => now);
    });

    test(
      'envía el desfase del dispositivo si el perfil no tiene uno',
      () async {
        await sync.syncFromProfile(null);

        expect(repository.saved, [-360]);
      },
    );

    test('no envía nada si el perfil ya tiene el desfase actual', () async {
      await sync.syncFromProfile(-360);
      await sync.sync();

      expect(repository.saved, isEmpty);
    });

    test('al cambiar de zona (UTC-6 → UTC+5:30) envía el nuevo desfase una sola vez', () async {
      await sync.syncFromProfile(-360);

      now.offset = const Duration(hours: 5, minutes: 30);
      await sync.sync();
      await sync.sync();

      expect(repository.saved, [330]);
    });

    test(
      'si el envío falla lo reintenta en la siguiente sincronización',
      () async {
        repository.error = Exception('sin red');
        await expectLater(sync.syncFromProfile(null), completes);

        repository.error = null;
        await sync.sync();

        expect(repository.saved, [-360, -360]);
      },
    );

    test('dos sincronizaciones simultáneas hacen un solo envío', () async {
      repository.gate = Completer<void>();

      final first = sync.syncFromProfile(null);
      final second = sync.sync();
      repository.gate!.complete();
      await Future.wait([first, second]);

      expect(repository.saved, [-360]);
    });

    test(
      'si el API no responde, el timeout libera la sincronización',
      () async {
        repository.gate = Completer<void>();
        sync = UtcOffsetSync(
          repository: repository,
          now: () => now,
          timeout: const Duration(milliseconds: 10),
        );

        await expectLater(sync.syncFromProfile(null), completes);
        expect(repository.saved, [-360]);
      },
    );
  });

  group('UtcOffsetApiRepository', () {
    test(
      'hace PATCH /users/me solo con preferences.utcOffsetMinutes',
      () async {
        late http.Request sent;
        final repository = UtcOffsetApiRepository(
          ApiClient(
            storage: FakeSessionStorage(),
            httpClient: MockClient((request) async {
              sent = request;
              return http.Response('{}', 200);
            }),
          ),
        );

        await repository.saveUtcOffset(-360);

        expect(sent.method, 'PATCH');
        expect(sent.url.path, '/api/v1/users/me');
        expect(jsonDecode(sent.body), {
          'preferences': {'utcOffsetMinutes': -360},
        });
      },
    );

    test('lanza si el API responde con error', () async {
      final repository = UtcOffsetApiRepository(
        ApiClient(
          storage: FakeSessionStorage(),
          httpClient: MockClient((_) async => http.Response('{}', 400)),
        ),
      );

      await expectLater(repository.saveUtcOffset(-360), throwsException);
    });
  });

  group('UserProfile.fromJson', () {
    test('lee preferences.utcOffsetMinutes y null si falta', () {
      final base = {
        'id': '1',
        'email': 'ana@test.com',
        'username': 'ana',
        'displayName': 'Ana',
      };

      expect(UserProfile.fromJson(base).utcOffsetMinutes, isNull);
      expect(
        UserProfile.fromJson({
          ...base,
          'preferences': {
            'notificationsEnabled': true,
            'utcOffsetMinutes': 540,
          },
        }).utcOffsetMinutes,
        540,
      );
    });
  });
}
