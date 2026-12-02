import 'privacy_notice.dart';

class ConsentRejectedException implements Exception {
  const ConsentRejectedException([
    this.message = 'Consentimiento no confirmado',
  ]);

  final String message;

  @override
  String toString() => message;
}

class ConsentReceipt {
  const ConsentReceipt({required this.version});

  final String version;
}

/// Consentimiento que el usuario ya registró en el servidor.
class ConsentStatus {
  const ConsentStatus({required this.acceptedVersion, this.acceptedAt});

  /// Versión del aviso que aceptó.
  final String acceptedVersion;

  /// Momento del registro; null si el servidor no lo informa.
  final DateTime? acceptedAt;
}

abstract class PrivacyRepository {
  Future<PrivacyNotice> fetchNotice();

  /// Solo hay recibo si el servidor confirma la misma [version].
  Future<ConsentReceipt> registerConsent({
    required String userId,
    required String version,
  });

  /// Consentimiento registrado por el usuario de la sesión. Devuelve null si
  /// el servidor no lo informa (p. ej. una API anterior sin el endpoint).
  Future<ConsentStatus?> fetchConsentStatus();
}
