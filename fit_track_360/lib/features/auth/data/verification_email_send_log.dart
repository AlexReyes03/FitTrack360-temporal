import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../domain/email_verification.dart';

/// Último envío del correo de verificación en el almacenamiento seguro del
/// dispositivo (QA-11). Guarda solo el correo y la hora del envío.
class SecureVerificationEmailSendLog implements VerificationEmailSendLog {
  SecureVerificationEmailSendLog({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'verification_email_last_sent';

  final FlutterSecureStorage _storage;

  @override
  Future<DateTime?> lastSentAt(String email) async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['email'] != _normalize(email)) return null;
      final at = decoded['at'];
      return at is String ? DateTime.tryParse(at) : null;
    } catch (_) {
      // Sin registro legible, el reenvío queda disponible (Firebase limita).
      return null;
    }
  }

  @override
  Future<void> recordSent(String email, DateTime at) async {
    try {
      await _storage.write(
        key: _key,
        value: jsonEncode({
          'email': _normalize(email),
          'at': at.toUtc().toIso8601String(),
        }),
      );
    } catch (_) {
      // Si no se puede guardar, la espera dura lo que la pantalla.
    }
  }

  static String _normalize(String email) => email.trim().toLowerCase();
}

/// Versión en memoria para pruebas.
class InMemoryVerificationEmailSendLog implements VerificationEmailSendLog {
  final Map<String, DateTime> sent = {};

  @override
  Future<DateTime?> lastSentAt(String email) async =>
      sent[email.trim().toLowerCase()];

  @override
  Future<void> recordSent(String email, DateTime at) async =>
      sent[email.trim().toLowerCase()] = at;
}
