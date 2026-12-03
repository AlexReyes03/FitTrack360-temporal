import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../domain/contact_launcher.dart';

/// [ContactLauncher] sobre `url_launcher` (O7). Abre la app del sistema y la
/// persona confirma ahí: sin `SEND_SMS` ni `CALL_PHONE`.
class UrlContactLauncher implements ContactLauncher {
  const UrlContactLauncher();

  @override
  Future<bool> open(Uri uri, {bool appOnly = false}) async {
    try {
      // `externalNonBrowserApplication` solo abre una app que no sea el
      // navegador (en iOS, un enlace universal): si WhatsApp no está
      // instalado devuelve `false` en vez de abrir la página de wa.me.
      return await launchUrl(
        uri,
        mode: appOnly
            ? LaunchMode.externalNonBrowserApplication
            : LaunchMode.externalApplication,
      );
    } on PlatformException {
      return false;
    }
  }
}
