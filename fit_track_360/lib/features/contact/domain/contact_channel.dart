import 'phone_number.dart';

/// Cómo se comunica la persona con el contacto elegido (O7).
enum ContactChannel { whatsapp, sms, call }

/// Enlace que abre la app del sistema con el número y el mensaje prellenados.
/// La persona confirma el envío (o la llamada) en esa app; FitTrack360 no
/// envía nada por su cuenta, por eso no necesita `SEND_SMS` ni `CALL_PHONE`.
///
/// El texto se codifica con `%20` y no con `+`, porque algunas apps de
/// mensajes muestran el `+` literal.
Uri contactUri(ContactChannel channel, PhoneNumber phone, String message) {
  final text = Uri.encodeComponent(message);
  return switch (channel) {
    ContactChannel.whatsapp => Uri(
      scheme: 'https',
      host: 'wa.me',
      path: '/${phone.digits}',
      query: 'text=$text',
    ),
    ContactChannel.sms => Uri(
      scheme: 'sms',
      path: phone.e164,
      query: 'body=$text',
    ),
    ContactChannel.call => Uri(scheme: 'tel', path: phone.e164),
  };
}
