import 'package:fit_track_360/design_system/components/page_header.dart';
import 'package:fit_track_360/design_system/components/secondary_button.dart';
import 'package:fit_track_360/features/auth/domain/auth_messages.dart';
import 'package:fit_track_360/features/auth/domain/email_verification.dart';
import 'package:fit_track_360/features/auth/presentation/email_verification_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'support/fake_auth_service.dart';
import 'support/fake_email_verification_repository.dart';

Future<GoRouter> _pump(
  WidgetTester tester,
  FakeEmailVerificationRepository repo, {
  bool emailJustSent = false,
}) async {
  final router = GoRouter(
    initialLocation: appVerifyEmailPath,
    routes: [
      GoRoute(
        path: appVerifyEmailPath,
        builder: (context, state) => EmailVerificationPage(
          repository: repo,
          emailJustSent: emailJustSent,
          resendCooldown: const Duration(seconds: 3),
        ),
      ),
      GoRoute(
        path: '/app',
        builder: (context, state) => const Scaffold(body: Text('HOME')),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const Scaffold(body: Text('LOGIN')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.pumpAndSettle();
  return router;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pump();
  await tester.pump();
}

SecondaryButton _resendButton(WidgetTester tester) =>
    tester.widget(find.byKey(const Key('verify-email-resend')));

void main() {
  testWidgets('usa PageHeader y explica a qué correo se envió el enlace', (
    tester,
  ) async {
    await _pump(tester, FakeEmailVerificationRepository(), emailJustSent: true);

    final header = tester.widget<PageHeader>(find.byType(PageHeader));
    expect(header.title, AuthMessages.verifyEmailTitle);
    expect(header.showBack, isFalse);
    expect(
      find.text(AuthMessages.verifyEmailSentTo('ana@test.com')),
      findsOneWidget,
    );
    expect(find.text(AuthMessages.verifyEmailSpamHint), findsOneWidget);
    expect(find.text(AuthMessages.verifyEmailConfirm), findsOneWidget);
    expect(find.text(AuthMessages.verifyEmailUseAnother), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('«Ya lo verifiqué» sin verificar muestra el aviso y se queda', (
    tester,
  ) async {
    final repo = FakeEmailVerificationRepository();
    await _pump(tester, repo);

    await _tap(tester, find.text(AuthMessages.verifyEmailConfirm));
    await tester.pumpAndSettle();

    expect(repo.refreshCalls, 1);
    expect(
      liveRegionWithText(AuthMessages.emailNotVerifiedYet),
      findsOneWidget,
    );
    expect(find.text('HOME'), findsNothing);
  });

  testWidgets('«Ya lo verifiqué» con el correo verificado entra a la app', (
    tester,
  ) async {
    final repo = FakeEmailVerificationRepository()..verified = true;
    await _pump(tester, repo);

    await _tap(tester, find.text(AuthMessages.verifyEmailConfirm));
    await tester.pumpAndSettle();

    expect(repo.completeCalls, 1);
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('tras el registro el reenvío espera y luego confirma con aviso', (
    tester,
  ) async {
    final repo = FakeEmailVerificationRepository();
    await _pump(tester, repo, emailJustSent: true);

    expect(find.text(AuthMessages.verifyEmailResendIn(3)), findsOneWidget);
    expect(_resendButton(tester).onPressed, isNull);

    await tester.pump(const Duration(seconds: 3));
    expect(find.text(AuthMessages.verifyEmailResend), findsOneWidget);
    expect(_resendButton(tester).onPressed, isNotNull);

    await _tap(tester, find.byKey(const Key('verify-email-resend')));
    await tester.pump(const Duration(milliseconds: 300));

    expect(repo.sendCalls, 1);
    expect(find.text(AuthMessages.verifyEmailResent), findsOneWidget);
    expect(find.text(AuthMessages.verifyEmailResendIn(3)), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('«Usar otra cuenta» cierra la sesión y vuelve al login', (
    tester,
  ) async {
    final repo = FakeEmailVerificationRepository();
    await _pump(tester, repo);

    await _tap(tester, find.text(AuthMessages.verifyEmailUseAnother));
    await tester.pumpAndSettle();

    expect(repo.useAnotherCalls, 1);
    expect(find.text('LOGIN'), findsOneWidget);
  });
}
