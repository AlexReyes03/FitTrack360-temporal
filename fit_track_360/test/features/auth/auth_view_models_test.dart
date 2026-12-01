import 'package:fit_track_360/core/async_state.dart';
import 'package:fit_track_360/features/auth/data/auth_api.dart';
import 'package:fit_track_360/features/auth/data/google_auth_gateway.dart';
import 'package:fit_track_360/features/auth/domain/auth_messages.dart';
import 'package:fit_track_360/features/auth/domain/auth_validators.dart';
import 'package:fit_track_360/features/auth/domain/email_verification.dart';
import 'package:fit_track_360/features/auth/presentation/auth_view_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_auth_service.dart';

class _GoogleAuth extends FakeAuthService {
  _GoogleAuth(this.error);

  final Object error;

  @override
  Future<AuthUser> loginWithGoogle({
    bool allowAutoRegister = false,
    bool privacyConsent = false,
    String privacyNoticeVersion = '2',
  }) async => throw error;
}

const _validForm = RegisterForm(
  displayName: 'Ana',
  username: 'ana_01',
  email: 'ana@test.com',
  password: 'Password1',
  confirmPassword: 'Password1',
);

void main() {
  group('AUD-02: correo sin verificar', () {
    test('login lleva a verificar sin mostrar un error', () async {
      final vm = LoginViewModel(
        auth: FakeAuthService()
          ..loginError = const EmailVerificationRequiredException(
            email: 'ana@test.com',
          ),
      );
      addTearDown(vm.dispose);

      expect(
        await vm.submit(email: 'ana@test.com', password: 'secreta123'),
        isFalse,
      );
      expect(vm.emailVerificationRequired, isTrue);
      expect(vm.errorMessage, isNull);
      expect(vm.isSubmitting, isFalse);
    });

    test('registro con correo y contraseña lleva a verificar', () async {
      final vm = RegisterViewModel(
        auth: FakeAuthService()
          ..registerError = const EmailVerificationRequiredException(),
      )..setPrivacyConsent(true);
      addTearDown(vm.dispose);

      expect(await vm.submit(_validForm), isFalse);
      expect(vm.emailVerificationRequired, isTrue);
      expect(vm.errorMessage, isNull);
    });

    test('un error normal no marca la verificación', () async {
      final auth = FakeAuthService()
        ..loginError = const EmailVerificationRequiredException();
      final vm = LoginViewModel(auth: auth);
      addTearDown(vm.dispose);

      await vm.submit(email: 'ana@test.com', password: 'secreta123');
      auth.loginError = const AuthApiException(AuthMessages.invalidCredentials);
      await vm.submit(email: 'ana@test.com', password: 'secreta123');
      expect(vm.emailVerificationRequired, isFalse);
      expect(vm.errorMessage, AuthMessages.invalidCredentials);
    });
  });

  test(
    'QA-06: login de una identidad huérfana ofrece crear el perfil',
    () async {
      final auth = FakeAuthService()
        ..loginError = const AuthApiException(
          'Usuario no sincronizado',
          statusCode: 401,
          serverMessage: 'Usuario no sincronizado',
        );
      final vm = LoginViewModel(auth: auth);
      addTearDown(vm.dispose);

      expect(
        await vm.submit(email: 'ana@test.com', password: 'secreta123'),
        isFalse,
      );
      expect(vm.errorMessage, AuthMessages.accountNotSynced);
      expect(vm.profileMissing, isTrue);

      auth.loginError = const AuthApiException(
        'Token invalido',
        statusCode: 401,
        serverMessage: 'Token invalido',
      );
      await vm.submit(email: 'ana@test.com', password: 'secreta123');
      expect(vm.profileMissing, isFalse);
    },
  );

  test('QA-06: cuenta ya eliminada también ofrece crear el perfil', () async {
    final vm = LoginViewModel(
      auth: FakeAuthService()
        ..loginError = const AuthApiException(
          'Cuenta eliminada',
          statusCode: 401,
          serverMessage: 'Cuenta eliminada',
        ),
    );
    addTearDown(vm.dispose);

    await vm.submit(email: 'ana@test.com', password: 'secreta123');
    expect(vm.errorMessage, AuthMessages.accountDeleted);
    expect(vm.profileMissing, isTrue);
  });

  test('login: cancelar Google no deja error ni carga', () async {
    final vm = LoginViewModel(
      auth: _GoogleAuth(const GoogleSignInCancelledException()),
    );
    addTearDown(vm.dispose);

    expect(await vm.submitGoogle(), isFalse);
    expect(vm.errorMessage, isNull);
    expect(vm.isGoogleLoading, isFalse);
  });

  test('login: error 500 de Google se traduce al genérico', () async {
    final vm = LoginViewModel(
      auth: _GoogleAuth(
        const AuthApiException('Internal server error', statusCode: 500),
      ),
    );
    addTearDown(vm.dispose);

    await vm.submitGoogle();
    expect(vm.errorMessage, AuthMessages.loginGeneric);
    expect(vm.state, isA<AsyncError<AuthUser>>());
  });

  test(
    'registro: aceptar el aviso limpia el motivo de consentimiento',
    () async {
      final auth = FakeAuthService();
      final vm = RegisterViewModel(auth: auth);
      addTearDown(vm.dispose);

      expect(await vm.submit(_validForm), isFalse);
      expect(vm.errorMessage, AuthMessages.consentRequired);
      expect(vm.consentMissing, isTrue);

      vm.setPrivacyConsent(true);
      expect(vm.errorMessage, isNull);
      expect(await vm.submit(_validForm), isTrue);
      expect(auth.registerCalls, 1);
    },
  );

  test('registro: Google sin consentimiento explica el motivo', () async {
    final vm = RegisterViewModel(auth: FakeAuthService());
    addTearDown(vm.dispose);

    expect(await vm.submitGoogle(), isFalse);
    expect(vm.errorMessage, AuthMessages.consentRequiredGoogle);
  });

  test(
    'registro: usuario inválido y contraseña corta marcan su campo',
    () async {
      final vm = RegisterViewModel(auth: FakeAuthService());
      addTearDown(vm.dispose);

      final ok = await vm.submit(
        const RegisterForm(
          displayName: 'Ana',
          username: 'a!',
          email: 'ana@test.com',
          password: 'corta',
          confirmPassword: 'corta',
        ),
      );

      expect(ok, isFalse);
      expect(vm.errorMessage, AuthMessages.invalidUsername);
      expect(vm.fieldErrors, {
        RegisterField.username: AuthMessages.invalidUsername,
        RegisterField.password: AuthMessages.passwordTooShort,
      });

      vm.fieldChanged(RegisterField.username, 'ana_01');
      expect(vm.fieldErrors.containsKey(RegisterField.username), isFalse);
      expect(
        vm.fieldErrors[RegisterField.password],
        AuthMessages.passwordTooShort,
      );
      vm.fieldChanged(RegisterField.password, 'Password1');
      expect(vm.fieldErrors, isEmpty);
    },
  );

  test('registro: un formulario válido no deja errores de campo', () async {
    final vm = RegisterViewModel(auth: FakeAuthService());
    addTearDown(vm.dispose);
    vm.setPrivacyConsent(true);

    expect(await vm.submit(_validForm), isTrue);
    expect(vm.fieldErrors, isEmpty);
  });

  test('registro: completar un campo quita su error inline', () async {
    final vm = RegisterViewModel(auth: FakeAuthService());
    addTearDown(vm.dispose);

    await vm.submit(
      const RegisterForm(
        displayName: '',
        username: '',
        email: '',
        password: '',
        confirmPassword: '',
      ),
    );
    expect(vm.missingFields, hasLength(5));
    vm.fieldChanged(RegisterField.username, 'ana');
    expect(vm.missingFields.contains(RegisterField.username), isFalse);
  });

  test('recuperar: no notifica tras dispose', () async {
    final auth = FakeAuthService();
    final vm = ForgotPasswordViewModel(auth: auth);
    final pending = vm.submit('ana@test.com');
    vm.dispose();
    await pending;
    expect(auth.resetCalls, 1);
  });
}
