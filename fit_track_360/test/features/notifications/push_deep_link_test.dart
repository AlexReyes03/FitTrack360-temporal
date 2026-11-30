import 'package:fit_track_360/features/notifications/domain/push_deep_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PushPayload.fromData', () {
    test('lee las keys del backend (notificationId, type, targetRoute)', () {
      final payload = PushPayload.fromData(
        {
          'notificationId': 'n-1',
          'type': 'REMINDER',
          'targetRoute': '/app/progreso',
        },
        title: 'Check-in',
        body: 'Registra tus medidas',
      );

      expect(payload.notificationId, 'n-1');
      expect(payload.type, 'REMINDER');
      expect(payload.targetRoute, '/app/progreso');
      expect(payload.title, 'Check-in');
      expect(payload.body, 'Registra tus medidas');
    });

    test('valores vacíos o no string quedan en null', () {
      final payload = PushPayload.fromData({
        'notificationId': '   ',
        'type': 42,
        'targetRoute': null,
      });

      expect(payload.notificationId, isNull);
      expect(payload.type, isNull);
      expect(payload.targetRoute, isNull);
    });

    test('un mapa vacío no lanza', () {
      final payload = PushPayload.fromData(const {});
      expect(payload.notificationId, isNull);
      expect(payload.targetRoute, isNull);
    });
  });

  group('resolveInternalRoute (whitelist)', () {
    test('acepta las rutas del router tal cual', () {
      for (final route in [
        '/app',
        '/app/notificaciones',
        '/app/perfil',
        '/app/entrenamientos',
        '/app/comidas',
        '/app/progreso',
        '/app/ejercicios',
        '/app/rutinas',
      ]) {
        expect(resolveInternalRoute(route), route, reason: route);
      }
    });

    test('traduce los alias que hoy manda el backend', () {
      expect(resolveInternalRoute('/app/entrenamiento'), '/app/entrenamientos');
      expect(resolveInternalRoute('/app/nutricion'), '/app/comidas');
    });

    test('acepta detalle con id seguro', () {
      expect(
        resolveInternalRoute('/app/entrenamientos/abc-123'),
        '/app/entrenamientos/abc-123',
      );
      expect(
        resolveInternalRoute('/app/ejercicios/ex_9'),
        '/app/ejercicios/ex_9',
      );
      expect(resolveInternalRoute('/app/rutinas/r1'), '/app/rutinas/r1');
    });

    test('ignora espacios, barra final, query y fragmento', () {
      expect(resolveInternalRoute('  /app/perfil/  '), '/app/perfil');
      expect(resolveInternalRoute('/app/progreso?tab=fotos'), '/app/progreso');
      expect(resolveInternalRoute('/app/comidas#hoy'), '/app/comidas');
    });

    test('rechaza rutas desconocidas o malformadas', () {
      for (final raw in <String?>[
        null,
        '',
        '   ',
        'app/perfil',
        '/login',
        '/splash',
        '/app/admin',
        '/app/perfil/editar',
        '/app/tracker',
        '/app/foto',
        '/app/comidas/buscar',
        '/app/progreso/comparar',
        'https://evil.example/app',
        '//evil.example/app',
        'javascript:alert(1)',
        '/app/../login',
        '/app/entrenamientos/..',
        '/app/entrenamientos/a b',
        '/app/entrenamientos/%2e%2e',
        '/app/rutinas/${'x' * 200}',
        '/app\\perfil',
      ]) {
        expect(resolveInternalRoute(raw), isNull, reason: '$raw');
      }
    });
  });

  group('resolvePushTargetRoute', () {
    test('ruta válida navega a su destino', () {
      expect(
        resolvePushTargetRoute(
          const PushPayload(targetRoute: '/app/entrenamiento'),
        ),
        '/app/entrenamientos',
      );
    });

    test('sin ruta o ruta inválida cae al centro de notificaciones', () {
      expect(resolvePushTargetRoute(const PushPayload()), pushFallbackRoute);
      expect(
        resolvePushTargetRoute(const PushPayload(targetRoute: '/hack')),
        pushFallbackRoute,
      );
      expect(pushFallbackRoute, '/app/notificaciones');
    });
  });
}
