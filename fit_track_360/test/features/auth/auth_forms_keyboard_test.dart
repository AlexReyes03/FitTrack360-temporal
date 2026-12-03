// UX-06 (#226) y UX-02 (#222): teclado, autocompletado y «Volver» en los
// formularios de auth (login, registro y recuperar contraseña).
import 'package:fit_track_360/design_system/components/page_header.dart';
import 'package:fit_track_360/features/auth/domain/auth_messages.dart';
import 'package:fit_track_360/features/auth/presentation/forgot_password_page.dart';
import 'package:fit_track_360/features/auth/presentation/login_page.dart';
import 'package:fit_track_360/features/auth/presentation/register_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'support/fake_auth_service.dart';

Future<void> _pump(
  WidgetTester tester,
  FakeAuthService auth, {
  required String initialLocation,
}) async {
  final router = GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => LoginPage(authService: auth),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => RegisterPage(authService: auth),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => ForgotPasswordPage(authService: auth),
      ),
      GoRoute(
        path: '/app',
        builder: (context, state) => const Scaffold(body: Text('HOME')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.pumpAndSettle();
}

Finder get _fields => find.byType(TextField);

TextField _field(WidgetTester tester, int index) =>
    tester.widget<TextField>(_fields.at(index));

bool _hasFocus(WidgetTester tester, int index) => tester
    .widget<EditableText>(find.byType(EditableText).at(index))
    .focusNode
    .hasFocus;

/// Escribe en el campo [index] (lo enfoca) y pulsa la acción del teclado.
Future<void> _typeAndSubmit(
  WidgetTester tester,
  int index,
  String text,
  TextInputAction action,
) async {
  await tester.ensureVisible(_fields.at(index));
  await tester.pumpAndSettle();
  await tester.tap(_fields.at(index));
  await tester.pump();
  await tester.enterText(_fields.at(index), text);
  await tester.testTextInput.receiveAction(action);
  await tester.pumpAndSettle();
}

bool _finishedAutofill(WidgetTester tester) => tester.testTextInput.log.any(
  (call) => call.method == 'TextInput.finishAutofillContext',
);

bool _insideAutofillGroup(WidgetTester tester, int index) => find
    .ancestor(of: _fields.at(index), matching: find.byType(AutofillGroup))
    .evaluate()
    .isNotEmpty;

void main() {
  group('Login', () {
    testWidgets('acciones del teclado y autocompletado dentro del grupo', (
      tester,
    ) async {
      await _pump(tester, FakeAuthService(), initialLocation: '/login');

      expect(_fields, findsNWidgets(2));
      expect(_field(tester, 0).textInputAction, TextInputAction.next);
      expect(_field(tester, 0).autofillHints, [AutofillHints.email]);
      expect(_field(tester, 1).textInputAction, TextInputAction.done);
      expect(_field(tester, 1).autofillHints, [AutofillHints.password]);
      expect(_insideAutofillGroup(tester, 0), isTrue);
      expect(_insideAutofillGroup(tester, 1), isTrue);
    });

    testWidgets('«Siguiente» pasa a la contraseña y «Listo» inicia sesión', (
      tester,
    ) async {
      final auth = FakeAuthService();
      await _pump(tester, auth, initialLocation: '/login');

      await _typeAndSubmit(tester, 0, 'ana@test.com', TextInputAction.next);
      expect(_hasFocus(tester, 1), isTrue);
      expect(auth.loginCalls, 0);

      await _typeAndSubmit(tester, 1, 'Password1', TextInputAction.done);
      expect(auth.loginCalls, 1);
      expect(auth.lastEmail, 'ana@test.com');
      expect(_finishedAutofill(tester), isTrue);
      expect(find.text('HOME'), findsOneWidget);
    });

    testWidgets('si el login falla no confirma el autocompletado', (
      tester,
    ) async {
      final auth = FakeAuthService()..loginError = StateError('boom');
      await _pump(tester, auth, initialLocation: '/login');

      await _typeAndSubmit(tester, 0, 'ana@test.com', TextInputAction.next);
      await _typeAndSubmit(tester, 1, 'Password1', TextInputAction.done);

      expect(auth.loginCalls, 1);
      expect(_finishedAutofill(tester), isFalse);
    });
  });

  group('Registro', () {
    testWidgets('acciones del teclado y autocompletado dentro del grupo', (
      tester,
    ) async {
      await _pump(tester, FakeAuthService(), initialLocation: '/register');

      expect(_fields, findsNWidgets(5));
      const expected = [
        (TextInputAction.next, [AutofillHints.name]),
        (TextInputAction.next, [AutofillHints.username]),
        (TextInputAction.next, [AutofillHints.email]),
        (TextInputAction.next, [AutofillHints.newPassword]),
        (TextInputAction.done, [AutofillHints.newPassword]),
      ];
      for (var i = 0; i < expected.length; i++) {
        expect(_field(tester, i).textInputAction, expected[i].$1, reason: '$i');
        expect(_field(tester, i).autofillHints, expected[i].$2, reason: '$i');
        expect(_insideAutofillGroup(tester, i), isTrue, reason: '$i');
      }
    });

    testWidgets('«Siguiente» recorre los campos y «Listo» envía', (
      tester,
    ) async {
      final auth = FakeAuthService();
      await _pump(tester, auth, initialLocation: '/register');

      // Se acepta el aviso antes para que el envío final llegue al servicio.
      final consent = find.text(AuthMessages.privacyConsentLabel);
      await tester.ensureVisible(consent);
      await tester.pumpAndSettle();
      await tester.tap(consent);
      await tester.pumpAndSettle();

      const values = ['Ana', 'ana_01', 'ana@test.com', 'Password1'];
      for (var i = 0; i < values.length; i++) {
        await _typeAndSubmit(tester, i, values[i], TextInputAction.next);
        expect(_hasFocus(tester, i + 1), isTrue, reason: 'campo ${i + 1}');
      }
      expect(auth.registerCalls, 0);

      await _typeAndSubmit(tester, 4, 'Password1', TextInputAction.done);
      expect(auth.registerCalls, 1);
      expect(_finishedAutofill(tester), isTrue);
      expect(find.text('HOME'), findsOneWidget);
    });

    testWidgets('«Volver» del PageHeader es un botón y regresa al login', (
      tester,
    ) async {
      await _pump(tester, FakeAuthService(), initialLocation: '/register');

      final back = find.byType(GlassBackButton);
      expect(find.byType(PageHeader), findsOneWidget);
      expect(back, findsOneWidget);
      expect(
        tester.getSemantics(back),
        isSemantics(
          label: 'Volver',
          isButton: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );

      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.text(AuthMessages.loginTitle), findsOneWidget);
    });
  });

  group('Recuperar contraseña', () {
    testWidgets('el correo autocompleta y «Enviar» del teclado envía', (
      tester,
    ) async {
      final auth = FakeAuthService();
      await _pump(tester, auth, initialLocation: '/forgot-password');

      expect(_fields, findsOneWidget);
      expect(_field(tester, 0).textInputAction, TextInputAction.send);
      expect(_field(tester, 0).autofillHints, [AutofillHints.email]);

      await _typeAndSubmit(tester, 0, 'ana@test.com', TextInputAction.send);
      expect(auth.resetCalls, 1);
      expect(auth.lastEmail, 'ana@test.com');
      expect(find.text(AuthMessages.recoverySuccess), findsOneWidget);
    });

    testWidgets('«Volver» del PageHeader es un botón y regresa al login', (
      tester,
    ) async {
      await _pump(tester, FakeAuthService(), initialLocation: '/login');
      await tester.tap(find.text(AuthMessages.forgotPasswordLink));
      await tester.pumpAndSettle();
      expect(find.text(AuthMessages.recoveryTitle), findsOneWidget);

      final back = find.byType(GlassBackButton);
      expect(find.byType(PageHeader), findsOneWidget);
      expect(
        tester.getSemantics(back),
        isSemantics(label: 'Volver', isButton: true, hasTapAction: true),
      );

      // Con pila previa hace pop: vuelve al mismo login, no apila otro.
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.text(AuthMessages.loginTitle), findsOneWidget);
      expect(find.text(AuthMessages.recoveryTitle), findsNothing);
    });
  });
}
