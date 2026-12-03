// Prueba de integración del flujo principal (H5, QA-15 #342).
//
// Corre la app completa (FitTrackApp, router, shell, pantallas y ApiClient
// reales) en un simulador o emulador contra un API de NestJS real con
// PostgreSQL. Solo se sustituyen dos piezas que dependen de servicios
// externos:
//
// - La sesión de Firebase Auth: el API corre con `FIREBASE_AUTH_MODE=mock`,
//   que acepta tokens `mock:<uid>:<correo>` (prohibido en producción, AUD-01),
//   y la app lee ese token de una `SessionStorage` de prueba.
// - Las notificaciones push (FCM/APNs), que no existen en el simulador.
//
// Cómo correrla: `docs/pruebas.md`, sección «Prueba de integración».
import 'dart:convert';

import 'package:fit_track_360/app/app.dart';
import 'package:fit_track_360/core/session_storage.dart';
import 'package:fit_track_360/features/auth/data/auth_api.dart';
import 'package:fit_track_360/features/notifications/data/push_device_lifecycle_service.dart';
import 'package:fit_track_360/features/notifications/domain/push_deep_link.dart';
import 'package:fit_track_360/features/notifications/domain/push_message_source.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';

/// Sesión ya iniciada: simula que Firebase Auth restauró la sesión al abrir.
class _MockTokenSession implements SessionStorage {
  _MockTokenSession(this.token);

  String? token;

  @override
  Future<String?> readAccessToken({bool forceRefresh = false}) async => token;

  @override
  Future<String?> readRefreshToken() async => null;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {}

  @override
  Future<void> clear() async => token = null;
}

class _NoPushMessages implements PushMessageSource {
  @override
  Stream<PushPayload> get onForegroundMessage => const Stream.empty();

  @override
  Stream<PushPayload> get onMessageOpenedApp => const Stream.empty();

  @override
  Future<PushPayload?> getInitialMessage() async => null;
}

class _NoPushDevice implements PushDeviceLifecycle {
  @override
  Future<void> syncForActiveSession({
    required bool notificationsEnabled,
    bool requestPermissionIfNeeded = false,
  }) async {}

  @override
  Future<void> deactivateAndRevoke() async {}

  @override
  Future<void> dispose() async {}
}

/// Bombea cuadros hasta que [finder] aparezca. No usa `pumpAndSettle`
/// porque los indicadores de carga animan sin parar mientras llega la red.
Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) return;
  }
  fail('No apareció a tiempo: $finder');
}

Future<void> _pumpUntilGone(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isEmpty) return;
  }
  fail('No desapareció a tiempo: $finder');
}

/// Deja terminar transiciones de ruta y animaciones cortas.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  final field = find.descendant(
    of: find.byKey(Key(key)),
    matching: find.byType(EditableText),
  );
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
  await tester.pump();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final runId = DateTime.now().millisecondsSinceEpoch;
  final token = 'mock:it-$runId:it.$runId@example.com';
  final headers = {
    'Authorization': 'Bearer $token',
    'Content-Type': 'application/json',
  };
  Uri api(String path) => Uri.parse('$apiBaseUrl$path');

  Future<List<dynamic>> serverMeals() async {
    final response = await http.get(api('/api/v1/meals'), headers: headers);
    expect(response.statusCode, 200, reason: response.body);
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    return body is List ? body : (body as Map<String, dynamic>)['items'];
  }

  setUpAll(() async {
    final health = await http
        .get(api('/api/v1/health'))
        .timeout(const Duration(seconds: 5));
    expect(
      health.statusCode,
      200,
      reason: 'Levanta el API en $apiBaseUrl (ver docs/pruebas.md)',
    );
    // Perfil en PostgreSQL, como lo crea la app tras registrarse en Firebase.
    final register = await http.post(
      api('/api/v1/auth/register'),
      headers: headers,
      body: jsonEncode({
        'username': 'it_$runId',
        'displayName': 'Prueba de integración',
        'privacyConsent': true,
        'privacyNoticeVersion': '2',
      }),
    );
    expect(register.statusCode, 201, reason: register.body);
  });

  tearDownAll(() async {
    // Borra el perfil y sus datos (derecho de cancelación, S6).
    await http.delete(api('/api/v1/users/me'), headers: headers);
  });

  testWidgets(
    'sesión restaurada → Comidas: captura manual validada, alta en el API '
    'y baja con confirmación',
    (tester) async {
      final previousStorage = appSessionStorage;
      appSessionStorage = _MockTokenSession(token);
      addTearDown(() => appSessionStorage = previousStorage);

      await tester.pumpWidget(
        FitTrackApp(
          pushDeviceService: _NoPushDevice(),
          pushMessageSource: _NoPushMessages(),
        ),
      );

      // F1: con la sesión guardada, el splash entra directo al shell.
      await _pumpUntilFound(tester, find.text('Comidas'));
      expect(find.text('Inicio'), findsWidgets);

      // F6: Comidas carga del API y muestra su estado vacío.
      await tester.tap(find.text('Comidas'));
      await _pumpUntilFound(tester, find.text('Aún no registras comidas hoy'));
      expect(await serverMeals(), isEmpty);

      // Historia 3: sin llave de USDA se captura a mano.
      await tester.tap(find.text('Agregar alimento').first);
      await _pumpUntilFound(tester, find.text('Captura manual'));
      await tester.tap(find.text('Captura manual').last);
      await _pumpUntilFound(tester, find.byKey(const Key('manual-name')));

      const foodName = 'Avena de integración';
      await _type(tester, 'manual-name', foodName);
      await _type(tester, 'manual-portion', '100');
      await _type(tester, 'manual-kcal', '380');
      // F5: los macros (80 + 68 + 7 = 155 g) superan la porción de 100 g.
      await _type(tester, 'manual-protein', '80');
      await _type(tester, 'manual-carbs', '68');
      await _type(tester, 'manual-fat', '7');

      final addButton = find.textContaining('Agregar a ');
      await tester.ensureVisible(addButton.last);
      await tester.tap(addButton.last);
      await _pumpUntilFound(tester, find.textContaining('suman'));
      expect(await serverMeals(), isEmpty, reason: 'no debe enviarse');

      await _type(tester, 'manual-protein', '13');
      await tester.ensureVisible(addButton.last);
      await tester.tap(addButton.last);

      // F2 (alta y consulta): vuelve a Comidas con el alimento del API.
      await _pumpUntilFound(tester, find.textContaining(foodName));
      final created = await serverMeals();
      expect(created, hasLength(1));
      expect(jsonEncode(created), contains(foodName));

      // F2 (baja): menú del alimento → Eliminar → confirmación.
      await _settle(tester);
      final menu = find.byTooltip('Opciones de $foodName');
      await tester.ensureVisible(menu);
      await _settle(tester);
      await tester.tap(menu);
      await _pumpUntilFound(tester, find.text('Eliminar'));
      await _settle(tester);
      await tester.tap(find.text('Eliminar'));
      await _pumpUntilFound(tester, find.text('¿Eliminar este alimento?'));
      await _settle(tester);
      await tester.tap(find.text('Eliminar').last);

      await _pumpUntilGone(tester, find.textContaining(foodName));
      await _pumpUntilFound(tester, find.text('Aún no registras comidas hoy'));
      expect(await serverMeals(), isEmpty);
    },
  );
}
