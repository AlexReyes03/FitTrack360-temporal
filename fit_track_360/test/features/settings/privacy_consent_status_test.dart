import 'dart:convert';

import 'package:fit_track_360/core/network/api_client.dart';
import 'package:fit_track_360/features/settings/data/privacy_api_repository.dart';
import 'package:fit_track_360/features/settings/domain/privacy_repository.dart';
import 'package:fit_track_360/features/settings/presentation/privacy_notice_page.dart';
import 'package:fit_track_360/features/settings/presentation/privacy_notice_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fakes.dart';

/// QA-05 (#285): con sesión iniciada y el consentimiento de la versión vigente
/// ya registrado, el aviso se muestra en modo lectura y no pide aceptar otra vez.
void main() {
  final acceptedAt = DateTime.utc(2026, 11, 20, 18);

  group('PrivacyApiRepository.fetchConsentStatus', () {
    test('lee la versión aceptada y la fecha de /users/me', () async {
      final requests = <http.Request>[];
      final repo = PrivacyApiRepository(
        ApiClient(
          storage: FakeSessionStorage(),
          httpClient: MockClient((request) async {
            requests.add(request);
            return http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'privacyNoticeVersion': '2',
                  'privacyConsentAt': '2026-11-20T18:00:00.000Z',
                  'currentVersion': '2',
                  'upToDate': true,
                }),
              ),
              200,
            );
          }),
        ),
      );

      final status = await repo.fetchConsentStatus();

      expect(requests.single.method, 'GET');
      expect(requests.single.url.path, '/api/v1/users/me/privacy-consent');
      expect(requests.single.headers['Authorization'], 'Bearer access');
      expect(status!.acceptedVersion, '2');
      expect(status.acceptedAt, acceptedAt);
    });

    test('un API sin el endpoint (404) no inventa un consentimiento', () async {
      final repo = PrivacyApiRepository(
        ApiClient(
          storage: FakeSessionStorage(),
          httpClient: MockClient((_) async => http.Response('{}', 404)),
        ),
      );

      expect(await repo.fetchConsentStatus(), isNull);
    });
  });

  group('PrivacyNoticeViewModel', () {
    test('con la versión vigente aceptada queda en modo lectura', () async {
      final repo = FakePrivacyRepository(
        consentStatus: ConsentStatus(
          acceptedVersion: '2',
          acceptedAt: acceptedAt,
        ),
      );
      final vm = PrivacyNoticeViewModel(repo, userId: 'u1');

      await vm.load();

      expect(vm.alreadyAccepted, isTrue);
      expect(vm.canAcceptConsent, isFalse);
      expect(vm.acceptedAt, acceptedAt);
      await vm.acceptConsent();
      expect(repo.consents, isEmpty);
    });

    test('con una versión anterior aceptada vuelve a pedir aceptar', () async {
      final repo = FakePrivacyRepository(
        consentStatus: const ConsentStatus(acceptedVersion: '1'),
      );
      final vm = PrivacyNoticeViewModel(repo, userId: 'u1');

      await vm.load();

      expect(vm.alreadyAccepted, isFalse);
      expect(vm.canAcceptConsent, isTrue);
    });

    test('si la consulta falla conserva el formulario sin error', () async {
      final repo = FakePrivacyRepository(
        consentStatusError: const SessionExpiredException(),
      );
      final vm = PrivacyNoticeViewModel(repo, userId: 'u1');

      await vm.load();

      expect(vm.alreadyAccepted, isFalse);
      expect(vm.canAcceptConsent, isTrue);
      expect(vm.error, isNull);
    });

    test('sin sesión no consulta el consentimiento', () async {
      final repo = FakePrivacyRepository();
      final vm = PrivacyNoticeViewModel(repo);

      await vm.load();

      expect(repo.consentStatusCalls, 0);
      expect(vm.alreadyAccepted, isFalse);
    });
  });

  testWidgets('el aviso con consentimiento vigente no pide aceptar de nuevo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakePrivacyRepository(
      consentStatus: ConsentStatus(
        acceptedVersion: '2',
        acceptedAt: acceptedAt,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PrivacyNoticePage(userId: 'u1', repository: repo),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cuenta'), findsOneWidget);
    expect(
      find.text('Aceptaste esta versión del aviso el 20 de noviembre de 2026.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('privacy-consent-current')), findsOneWidget);
    expect(find.byKey(const Key('privacy-consent-checkbox')), findsNothing);
    expect(find.text('Aceptar aviso'), findsNothing);
  });

  testWidgets('sin consentimiento vigente sigue mostrando el formulario', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakePrivacyRepository(
      consentStatus: const ConsentStatus(acceptedVersion: '1'),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PrivacyNoticePage(userId: 'u1', repository: repo),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('privacy-consent-current')), findsNothing);
    expect(find.byKey(const Key('privacy-consent-checkbox')), findsOneWidget);
    expect(find.text('Aceptar aviso'), findsOneWidget);
  });
}
