import 'dart:async';

import 'utc_offset_repository.dart';

/// Mantiene el desfase UTC guardado en el API igual al del dispositivo
/// (A-13, AUD-10).
///
/// Los recordatorios diarios calculan el día local del usuario con este
/// valor, igual que el dashboard con el `utcOffsetMinutes` que manda Inicio.
/// Solo envía algo si el desfase cambió (primer uso, viaje o horario de
/// verano). Es best-effort: con timeout corto y sin propagar errores.
class UtcOffsetSync {
  UtcOffsetSync({
    required this.repository,
    DateTime Function()? now,
    this.timeout = const Duration(seconds: 5),
  }) : _now = now ?? DateTime.now;

  final UtcOffsetRepository repository;
  final DateTime Function() _now;
  final Duration timeout;

  /// Último desfase que el API tiene guardado (null si no se conoce).
  int? _saved;
  Future<void>? _inFlight;

  /// Sincroniza a partir del valor que devolvió `GET /users/me`.
  Future<void> syncFromProfile(int? savedUtcOffsetMinutes) {
    _saved = savedUtcOffsetMinutes;
    return sync();
  }

  /// Envía el desfase actual si difiere del guardado. Úsalo al volver a la
  /// app: el dispositivo pudo cambiar de zona mientras estaba en segundo plano.
  Future<void> sync() {
    final inFlight = _inFlight;
    if (inFlight != null) return inFlight;
    final current = _now().timeZoneOffset.inMinutes;
    if (current == _saved) return Future.value();
    return _inFlight = _send(current).whenComplete(() => _inFlight = null);
  }

  Future<void> _send(int utcOffsetMinutes) async {
    try {
      await repository.saveUtcOffset(utcOffsetMinutes).timeout(timeout);
      _saved = utcOffsetMinutes;
    } catch (_) {
      // Sin red o API caído: se reintenta en la siguiente sincronización.
    }
  }
}
