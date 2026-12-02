import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:fit_track_360/features/notifications/data/firebase_push_message_source.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('traduce RemoteMessage con el contrato del backend', () {
    const message = RemoteMessage(
      data: {
        'notificationId': 'n-9',
        'type': 'NEW_LOGIN',
        'targetRoute': '/app/perfil',
      },
      notification: RemoteNotification(
        title: 'Nuevo inicio de sesión',
        body: 'Se inició sesión en iOS',
      ),
    );

    final payload = FirebasePushMessageSource.toPushPayload(message);

    expect(payload.notificationId, 'n-9');
    expect(payload.type, 'NEW_LOGIN');
    expect(payload.targetRoute, '/app/perfil');
    expect(payload.title, 'Nuevo inicio de sesión');
    expect(payload.body, 'Se inició sesión en iOS');
  });

  test('mensaje solo de datos no lanza', () {
    final payload = FirebasePushMessageSource.toPushPayload(
      const RemoteMessage(data: {'type': 'SYSTEM'}),
    );
    expect(payload.title, isNull);
    expect(payload.targetRoute, isNull);
  });

  test('sin Firebase inicializado degrada sin lanzar', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final source = FirebasePushMessageSource();

    expect(await source.getInitialMessage(), isNull);
    expect(await source.onForegroundMessage.isEmpty, isTrue);
    expect(await source.onMessageOpenedApp.isEmpty, isTrue);
  });
}
