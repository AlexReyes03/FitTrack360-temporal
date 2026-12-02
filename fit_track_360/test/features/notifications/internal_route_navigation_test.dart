import 'package:fit_track_360/features/notifications/domain/internal_route_navigation.dart';
import 'package:fit_track_360/features/notifications/domain/push_deep_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('internalRouteKind (QA-09)', () {
    test('las raíces de las 6 pestañas se abren cambiando de rama', () {
      for (final route in appShellTabRoutes) {
        expect(internalRouteKind(route), InternalRouteKind.tab, reason: route);
      }
    });

    test('las pantallas anidadas en una rama también usan go', () {
      expect(
        internalRouteKind('/app/entrenamientos/s-1'),
        InternalRouteKind.tab,
      );
      expect(internalRouteKind('/app/ejercicios/e-1'), InternalRouteKind.tab);
      expect(
        internalRouteKind('/app/progreso/comparar'),
        InternalRouteKind.tab,
      );
    });

    test('las pantallas fuera del shell se apilan', () {
      for (final route in const [
        '/app/notificaciones',
        '/app/rutinas',
        '/app/rutinas/r-1',
        '/app/foto',
        '/app/tracker',
        '/app/comidas/buscar',
        '/app/entrenamientos/s-1/extra',
        '/app/comidas-extra',
      ]) {
        expect(
          internalRouteKind(route),
          InternalRouteKind.stacked,
          reason: route,
        );
      }
    });

    test('toda la whitelist del push tiene una clasificación esperada', () {
      const expected = <String, InternalRouteKind>{
        '/app': InternalRouteKind.tab,
        '/app/notificaciones': InternalRouteKind.stacked,
        '/app/perfil': InternalRouteKind.tab,
        '/app/entrenamientos': InternalRouteKind.tab,
        '/app/comidas': InternalRouteKind.tab,
        '/app/progreso': InternalRouteKind.tab,
        '/app/ejercicios': InternalRouteKind.tab,
        '/app/rutinas': InternalRouteKind.stacked,
      };
      expect(expected.keys.toSet(), pushWhitelistedRoutes);
      for (final route in pushWhitelistedRoutes) {
        expect(internalRouteKind(route), expected[route], reason: route);
      }
    });

    test('los alias del backend se clasifican ya resueltos', () {
      expect(
        internalRouteKind(resolveInternalRoute('/app/entrenamiento')!),
        InternalRouteKind.tab,
      );
      expect(
        internalRouteKind(resolveInternalRoute('/app/nutricion')!),
        InternalRouteKind.tab,
      );
    });
  });
}
