import 'dart:ui' show Rect;

/// Hoja de compartir del sistema para el texto del mensaje (O10), la
/// alternativa cuando no hay WhatsApp ni SMS.
abstract class MessageSharer {
  /// Lanza si la hoja no se pudo abrir; cancelarla no es un error.
  /// [origin] ancla la hoja en iPad (coordenadas globales del botón).
  Future<void> shareText(String text, {Rect? origin});
}
