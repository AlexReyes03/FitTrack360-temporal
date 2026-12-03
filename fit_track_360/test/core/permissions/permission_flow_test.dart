// Spec PERM-01 (#344, enunciado 4.2 reglas 2 y 3) -> pruebas:
// - Ya concedido: no muestra la pantalla previa ni pide al sistema.
// - Ya denegado para siempre (o restringido): sin pantalla previa; devuelve
//   el estado permanente para que la vista ofrezca «Abrir ajustes».
// - Sin decidir: pantalla previa con qué se usa, para qué y qué pasa si se
//   niega; «Continuar» pide al sistema y respeta concedido, denegado y
//   denegado permanentemente; «Ahora no» no llama al sistema.
import 'package:fit_track_360/core/permissions/permission_flow.dart';
import 'package:fit_track_360/core/permissions/permission_rationale.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';

void main() {
  group('outcomeFromStatus', () {
    final casos = {
      PermissionStatus.granted: PermissionOutcome.granted,
      PermissionStatus.limited: PermissionOutcome.granted,
      PermissionStatus.provisional: PermissionOutcome.granted,
      PermissionStatus.denied: PermissionOutcome.denied,
      PermissionStatus.permanentlyDenied: PermissionOutcome.permanentlyDenied,
      PermissionStatus.restricted: PermissionOutcome.permanentlyDenied,
    };
    casos.forEach((status, outcome) {
      test('$status -> $outcome', () {
        expect(outcomeFromStatus(status), outcome);
      });
    });
  });

  group('requestPermissionInContext', () {
    late int requests;
    PermissionOutcome? result;

    Future<void> run(
      WidgetTester tester, {
      required PermissionStatus current,
      PermissionStatus answer = PermissionStatus.granted,
    }) async {
      requests = 0;
      result = null;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await requestPermissionInContext(
                  context: context,
                  rationale: PermissionRationales.camera,
                  status: () async => current,
                  request: () async {
                    requests++;
                    return answer;
                  },
                );
              },
              child: const Text('Tomar foto'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Tomar foto'));
      await tester.pumpAndSettle();
    }

    Future<void> tapKey(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    testWidgets('ya concedido: sin pantalla previa', (tester) async {
      await run(tester, current: PermissionStatus.granted);
      expect(find.text('¿Usar la cámara?'), findsNothing);
      expect(requests, 0);
      expect(result, PermissionOutcome.granted);
    });

    testWidgets('ya denegado para siempre: sin pantalla previa', (
      tester,
    ) async {
      await run(tester, current: PermissionStatus.permanentlyDenied);
      expect(find.text('¿Usar la cámara?'), findsNothing);
      expect(requests, 0);
      expect(result, PermissionOutcome.permanentlyDenied);
    });

    testWidgets('la pantalla previa explica uso, finalidad y alternativa', (
      tester,
    ) async {
      await run(tester, current: PermissionStatus.denied);
      expect(find.text('¿Usar la cámara?'), findsOneWidget);
      expect(find.text('Qué usamos'), findsOneWidget);
      expect(find.text('Para qué'), findsOneWidget);
      expect(find.text('Si no lo permites'), findsOneWidget);
      expect(find.text(PermissionRationales.camera.ifDenied), findsOneWidget);
      expect(requests, 0);
    });

    for (final (answer, outcome) in [
      (PermissionStatus.granted, PermissionOutcome.granted),
      (PermissionStatus.denied, PermissionOutcome.denied),
      (PermissionStatus.permanentlyDenied, PermissionOutcome.permanentlyDenied),
    ]) {
      testWidgets('«Continuar» y el sistema responde $answer', (tester) async {
        await run(tester, current: PermissionStatus.denied, answer: answer);
        await tapKey(tester, 'permission-rationale-continue');
        expect(requests, 1);
        expect(result, outcome);
      });
    }

    testWidgets('«Ahora no» no llama al sistema', (tester) async {
      await run(tester, current: PermissionStatus.denied);
      await tapKey(tester, 'permission-rationale-cancel');
      expect(requests, 0);
      expect(result, PermissionOutcome.dismissed);
    });
  });

  test('cada pantalla previa tiene textos específicos y completos', () {
    for (final r in [
      PermissionRationales.camera,
      PermissionRationales.location,
      PermissionRationales.notifications,
      PermissionRationales.biometrics,
    ]) {
      expect(r.title, startsWith('¿'));
      for (final text in [r.uses, r.purpose, r.ifDenied]) {
        expect(text, endsWith('.'));
        expect(text, isNot(contains('La app necesita acceso')));
      }
    }
  });
}
