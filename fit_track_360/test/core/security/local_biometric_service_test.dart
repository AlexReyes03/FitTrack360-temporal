// Spec O1 (docs/permisos.md, issues #131 y #344) -> pruebas:
// - O1-1 availability: `available` si hay biometría registrada; `needsSetup`
//   si hay sensor pero no registro o (iOS) Face ID negado; `unsupported` sin
//   sensor o ante un error.
// - O1-2 authenticate pide solo biometría (biometricOnly) con el motivo dado.
// - O1-3 authenticate nunca lanza: tres estados (éxito, fallo y bloqueado por
//   el sistema, que es como llega Face ID negado a la app).
// - O1-4 La app solo recibe el resultado; no maneja datos biométricos.
import 'package:fit_track_360/core/security/biometric_service.dart';
import 'package:fit_track_360/core/security/local_biometric_service.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeAuthPlugin implements AuthPlugin {
  bool canCheck = true;
  bool enrolled = true;
  bool result = true;
  Object? error;
  String? lastReason;
  bool? lastBiometricOnly;

  @override
  Future<bool> canCheckBiometrics() async {
    if (error != null) throw error!;
    return canCheck;
  }

  @override
  Future<bool> hasEnrolledBiometrics() async {
    if (error != null) throw error!;
    return enrolled;
  }

  @override
  Future<bool> authenticate({
    required String reason,
    required bool biometricOnly,
  }) async {
    lastReason = reason;
    lastBiometricOnly = biometricOnly;
    if (error != null) throw error!;
    return result;
  }

  int settingsOpened = 0;

  @override
  Future<bool> openSettings() async {
    settingsOpened++;
    return true;
  }
}

void main() {
  late FakeAuthPlugin plugin;
  late LocalBiometricService service;

  setUp(() {
    plugin = FakeAuthPlugin();
    service = LocalBiometricService(plugin: plugin);
  });

  group('O1-1 availability', () {
    test('available si puede revisar biometría y hay una registrada', () async {
      expect(await service.availability(), BiometricAvailability.available);
    });

    test('unsupported si el equipo no admite biometría', () async {
      plugin.canCheck = false;
      expect(await service.availability(), BiometricAvailability.unsupported);
    });

    test('needsSetup si no hay registro o se negó Face ID', () async {
      plugin.enrolled = false;
      expect(await service.availability(), BiometricAvailability.needsSetup);
    });

    test('unsupported ante un error del sistema', () async {
      plugin.error = PlatformException(code: 'NotAvailable');
      expect(await service.availability(), BiometricAvailability.unsupported);
    });

    test('unsupported si falta el plugin (web)', () async {
      plugin.error = MissingPluginException();
      expect(await service.availability(), BiometricAvailability.unsupported);
    });
  });

  group('O1-2 authenticate', () {
    test('usa biometricOnly y el motivo dado', () async {
      final ok = await service.authenticate(reason: 'Confirma tu identidad');
      expect(ok, BiometricResult.success);
      expect(plugin.lastBiometricOnly, isTrue);
      expect(plugin.lastReason, 'Confirma tu identidad');
    });

    test('devuelve false si el usuario cancela o falla', () async {
      plugin.result = false;
      expect(
        await service.authenticate(reason: 'Confirma'),
        BiometricResult.failed,
      );
    });

    for (final code in [
      LocalAuthExceptionCode.noBiometricHardware,
      LocalAuthExceptionCode.noBiometricsEnrolled,
      LocalAuthExceptionCode.noCredentialsSet,
    ]) {
      test('bloqueado si el sistema responde ${code.name}', () async {
        plugin.error = LocalAuthException(code: code);
        expect(
          await service.authenticate(reason: 'Confirma'),
          BiometricResult.blocked,
        );
      });
    }

    test('cancelar no bloquea: se puede reintentar', () async {
      plugin.error = const LocalAuthException(
        code: LocalAuthExceptionCode.userCanceled,
      );
      expect(
        await service.authenticate(reason: 'Confirma'),
        BiometricResult.failed,
      );
    });

    test('abre los ajustes de la app', () async {
      await service.openSystemSettings();
      expect(plugin.settingsOpened, 1);
    });
  });

  group('O1-3 authenticate nunca lanza', () {
    for (final error in <Object>[
      PlatformException(code: 'LockedOut'),
      MissingPluginException(),
      StateError('inesperado'),
    ]) {
      test('devuelve fallo ante ${error.runtimeType}', () async {
        plugin.error = error;
        expect(
          await service.authenticate(reason: 'Confirma'),
          BiometricResult.failed,
        );
      });
    }
  });
}
