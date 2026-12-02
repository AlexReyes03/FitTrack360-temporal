import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../domain/email_verification.dart';

/// Registro pendiente en el almacenamiento seguro del dispositivo (AUD-02).
///
/// Solo guarda usuario, nombre y versión del aviso aceptado: nunca la
/// contraseña ni tokens.
class SecurePendingRegistrationStore implements PendingRegistrationStore {
  SecurePendingRegistrationStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'pending_registration';

  final FlutterSecureStorage _storage;

  @override
  Future<PendingRegistration?> read(String uid) async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final pending = PendingRegistration.fromJson(decoded);
      return pending?.uid == uid ? pending : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(PendingRegistration registration) =>
      _storage.write(key: _key, value: jsonEncode(registration.toJson()));

  @override
  Future<void> clear() async {
    try {
      await _storage.delete(key: _key);
    } catch (_) {
      // Si no se puede borrar, `read` lo ignora para otras cuentas.
    }
  }
}

/// Versión en memoria para pruebas.
class InMemoryPendingRegistrationStore implements PendingRegistrationStore {
  PendingRegistration? value;

  @override
  Future<PendingRegistration?> read(String uid) async =>
      value?.uid == uid ? value : null;

  @override
  Future<void> save(PendingRegistration registration) async =>
      value = registration;

  @override
  Future<void> clear() async => value = null;
}
