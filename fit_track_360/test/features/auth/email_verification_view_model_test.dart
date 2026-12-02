import 'dart:async';

import 'package:fit_track_360/features/auth/data/auth_api.dart';
import 'package:fit_track_360/features/auth/data/verification_email_send_log.dart';
import 'package:fit_track_360/features/auth/domain/auth_messages.dart';
import 'package:fit_track_360/features/auth/domain/email_verification.dart';
import 'package:fit_track_360/features/auth/presentation/email_verification_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_email_verification_repository.dart';

final _now = DateTime.utc(2026, 12, 1, 10);

EmailVerificationViewModel _vm(
  FakeEmailVerificationRepository repo, {
  bool emailJustSent = false,
  Duration cooldown = const Duration(seconds: 3),
  VerificationEmailSendLog? sendLog,
}) {
  final vm = EmailVerificationViewModel(
    repository: repo,
    emailJustSent: emailJustSent,
    resendCooldown: cooldown,
    sendLog: sendLog ?? InMemoryVerificationEmailSendLog(),
    clock: () => _now,
  );
  addTearDown(vm.dispose);
  return vm;
}

void main() {
  group('«Ya lo verifiqué»', () {
    test('sin verificar: no completa y explica qué hacer', () async {
      final repo = FakeEmailVerificationRepository();
      final vm = _vm(repo);

      expect(await vm.confirmVerified(), isFalse);
      expect(repo.refreshCalls, 1);
      expect(repo.completeCalls, 0);
      expect(vm.completed, isFalse);
      expect(vm.errorMessage, AuthMessages.emailNotVerifiedYet);
      expect(vm.isChecking, isFalse);
    });

    test('verificado: completa el inicio de sesión', () async {
      final repo = FakeEmailVerificationRepository()..verified = true;
      final vm = _vm(repo);

      expect(await vm.confirmVerified(), isTrue);
      expect(repo.completeCalls, 1);
      expect(vm.completed, isTrue);
      expect(vm.errorMessage, isNull);
    });

    test(
      'si Nest aún ve el correo sin verificar, no muestra un error genérico',
      () async {
        final repo = FakeEmailVerificationRepository()
          ..verified = true
          ..completeError = const EmailVerificationRequiredException();
        final vm = _vm(repo);

        expect(await vm.confirmVerified(), isFalse);
        expect(vm.errorMessage, AuthMessages.emailNotVerifiedYet);
      },
    );

    test('traduce errores de la API sin texto técnico', () async {
      final repo = FakeEmailVerificationRepository()
        ..verified = true
        ..completeError = const AuthApiException(
          'Ya existe',
          statusCode: 409,
          serverMessage: 'El correo ya esta registrado',
        );
      final vm = _vm(repo);

      await vm.confirmVerified();
      expect(vm.errorMessage, AuthMessages.emailAlreadyRegistered);
    });

    test('marca carga mientras comprueba e ignora toques repetidos', () async {
      final repo = FakeEmailVerificationRepository()..verified = true;
      repo.gate = Completer<void>();
      final vm = _vm(repo);

      final first = vm.confirmVerified();
      expect(vm.isChecking, isTrue);
      expect(await vm.confirmVerified(), isFalse);
      repo.gate!.complete();
      expect(await first, isTrue);
      expect(repo.refreshCalls, 1);
    });
  });

  group('«Reenviar correo»', () {
    // testWidgets corre en un reloj falso: `pump(duración)` avanza el Timer.
    testWidgets(
      'desde el registro arranca con espera y el texto de recién enviado',
      (tester) async {
        final vm = _vm(FakeEmailVerificationRepository(), emailJustSent: true);

        expect(vm.instructions, AuthMessages.verifyEmailSentTo('ana@test.com'));
        expect(vm.resendSecondsLeft, 3);
        expect(vm.canResend, isFalse);

        await tester.pump(const Duration(seconds: 1));
        expect(vm.resendSecondsLeft, 2);
        await tester.pump(const Duration(seconds: 2));
        expect(vm.resendSecondsLeft, 0);
        expect(vm.canResend, isTrue);
      },
    );

    test('desde el login se puede reenviar de inmediato', () {
      final vm = _vm(FakeEmailVerificationRepository());
      expect(
        vm.instructions,
        AuthMessages.verifyEmailPendingFor('ana@test.com'),
      );
      expect(vm.canResend, isTrue);
    });

    testWidgets('reenvía y vuelve a esperar antes del siguiente envío', (
      tester,
    ) async {
      final repo = FakeEmailVerificationRepository();
      final vm = _vm(repo);

      expect(await vm.resend(), isTrue);
      expect(repo.sendCalls, 1);
      expect(vm.resendSecondsLeft, 3);
      expect(vm.instructions, AuthMessages.verifyEmailSentTo('ana@test.com'));

      expect(await vm.resend(), isFalse);
      expect(repo.sendCalls, 1);

      await tester.pump(const Duration(seconds: 3));
      expect(await vm.resend(), isTrue);
      expect(repo.sendCalls, 2);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('un fallo muestra mensaje en español y también espera', (
      tester,
    ) async {
      final repo = FakeEmailVerificationRepository()
        ..sendError = const AuthApiException(AuthMessages.tooManyRequests);
      final vm = _vm(repo);

      expect(await vm.resend(), isFalse);
      expect(vm.errorMessage, AuthMessages.tooManyRequests);
      expect(vm.canResend, isFalse);
      await tester.pump(const Duration(seconds: 3));
    });

    test('un fallo desconocido usa el mensaje de reenvío', () async {
      final repo = FakeEmailVerificationRepository()
        ..sendError = StateError('x');
      final vm = _vm(repo);

      expect(await vm.resend(), isFalse);
      expect(vm.errorMessage, AuthMessages.verifyEmailResendGeneric);
    });
  });

  test('«Usar otra cuenta» cierra la sesión', () async {
    final repo = FakeEmailVerificationRepository();
    final vm = _vm(repo);

    await vm.useAnotherAccount();
    expect(repo.useAnotherCalls, 1);
    expect(vm.signedOut, isTrue);
  });

  group('QA-11: la espera de «Reenviar correo» sobrevive al relanzar', () {
    const minute = Duration(seconds: 60);

    test('desde el registro guarda la hora del envío', () async {
      final log = InMemoryVerificationEmailSendLog();
      _vm(FakeEmailVerificationRepository(), emailJustSent: true, sendLog: log);
      await pumpEventQueue();

      expect(await log.lastSentAt('ana@test.com'), _now);
    });

    test('un reenvío también guarda la hora', () async {
      final log = InMemoryVerificationEmailSendLog();
      final vm = _vm(FakeEmailVerificationRepository(), sendLog: log);
      await pumpEventQueue();

      expect(await vm.resend(), isTrue);
      await pumpEventQueue();
      expect(await log.lastSentAt('ana@test.com'), _now);
    });

    testWidgets('al reabrir dentro de la espera sigue bloqueado lo que falta', (
      tester,
    ) async {
      final log = InMemoryVerificationEmailSendLog()
        ..sent['ana@test.com'] = _now.subtract(const Duration(seconds: 20));
      final repo = FakeEmailVerificationRepository();
      final vm = _vm(repo, cooldown: minute, sendLog: log);
      await tester.pump();

      expect(vm.resendSecondsLeft, 40);
      expect(vm.canResend, isFalse);
      expect(await vm.resend(), isFalse);
      expect(repo.sendCalls, 0);

      await tester.pump(const Duration(seconds: 40));
      expect(vm.canResend, isTrue);
    });

    testWidgets('pasada la espera se puede reenviar de inmediato', (
      tester,
    ) async {
      final log = InMemoryVerificationEmailSendLog()
        ..sent['ana@test.com'] = _now.subtract(const Duration(seconds: 61));
      final vm = _vm(
        FakeEmailVerificationRepository(),
        cooldown: minute,
        sendLog: log,
      );
      await tester.pump();

      expect(vm.resendSecondsLeft, 0);
      expect(vm.canResend, isTrue);
    });

    testWidgets('el envío a otro correo no bloquea esta cuenta', (
      tester,
    ) async {
      final log = InMemoryVerificationEmailSendLog()
        ..sent['otra@test.com'] = _now;
      final vm = _vm(
        FakeEmailVerificationRepository(),
        cooldown: minute,
        sendLog: log,
      );
      await tester.pump();

      expect(vm.canResend, isTrue);
    });
  });
}
