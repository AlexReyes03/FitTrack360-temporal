/// Guarda el desfase UTC del dispositivo en la configuración del usuario
/// (`preferences.utcOffsetMinutes`, A-13). Lo usan los recordatorios diarios
/// para saber cuál es "hoy" para el usuario.
abstract interface class UtcOffsetRepository {
  Future<void> saveUtcOffset(int utcOffsetMinutes);
}
