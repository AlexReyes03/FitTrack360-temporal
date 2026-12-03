/// Abre WhatsApp, Mensajes o Teléfono con un enlace `https://wa.me/`, `sms:`
/// o `tel:` (O7). La implementación con `url_launcher` vive en
/// `data/url_contact_launcher.dart`.
abstract class ContactLauncher {
  /// Abre [uri] fuera de la app. Devuelve `false` si ninguna app lo atiende.
  ///
  /// Con [appOnly] no se cae al navegador: sirve para saber si WhatsApp está
  /// instalado en lugar de abrir la página de `wa.me`.
  Future<bool> open(Uri uri, {bool appOnly = false});
}
