import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Contacto elegido en el selector del sistema (O7). Solo se usa para abrir
/// la app de mensajes; no se guarda ni se sube.
class PickedContact {
  const PickedContact({required this.phone, this.name = ''});

  final String phone;
  final String name;
}

/// Selector de contactos del sistema (O7), sin `READ_CONTACTS`.
abstract class ContactPicker {
  /// `null` si la persona cancela. Lanza [ContactPickerUnavailable] si el
  /// dispositivo no tiene selector.
  Future<PickedContact?> pickPhone();
}

class ContactPickerUnavailable implements Exception {
  const ContactPickerUnavailable();
}

/// Implementación con un canal propio: `MainActivity.kt` (ACTION_PICK sobre
/// teléfonos) y `AppDelegate.swift` (`CNContactPickerViewController`). Ambos
/// selectores corren en el sistema y solo entregan el contacto elegido.
class SystemContactPicker implements ContactPicker {
  SystemContactPicker({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('fittrack360/contact_picker');

  final MethodChannel _channel;

  @override
  Future<PickedContact?> pickPhone() async {
    try {
      final result = await _channel.invokeMapMethod<String, Object?>(
        'pickPhone',
      );
      final phone = result?['phone'];
      if (phone is! String || phone.trim().isEmpty) return null;
      final name = result?['name'];
      return PickedContact(phone: phone, name: name is String ? name : '');
    } on PlatformException {
      throw const ContactPickerUnavailable();
    } on MissingPluginException {
      throw const ContactPickerUnavailable();
    }
  }
}

/// Canal para enviar el mensaje; la persona confirma en la app del sistema.
enum MessageChannel { whatsapp, sms }

/// Abre WhatsApp (`https://wa.me/`) o Mensajes (`sms:`) con el texto listo.
/// Sin `SEND_SMS` ni `CALL_PHONE`: la app del sistema envía.
abstract class MessageLauncher {
  Future<bool> open({
    required MessageChannel channel,
    required String phone,
    required String text,
  });
}

/// Lada que se agrega a números de 10 dígitos para `wa.me`, que exige el
/// formato internacional (FitTrack360 se usa en México).
const defaultCountryCode = '52';

/// Deja solo dígitos y el `+` inicial. Devuelve `null` si no parece un
/// teléfono (menos de 8 dígitos o más de 15, el máximo de E.164).
String? normalizePhone(String raw) {
  final trimmed = raw.trim();
  final digits = trimmed.replaceAll(RegExp(r'\D'), '');
  if (digits.length < 8 || digits.length > 15) return null;
  return trimmed.startsWith('+') ? '+$digits' : digits;
}

/// Número para `wa.me`: sin `+` y con lada de país.
String whatsappNumber(String phone) {
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  if (phone.trim().startsWith('+')) return digits;
  return digits.length == 10 ? '$defaultCountryCode$digits' : digits;
}

Uri messageUri({
  required MessageChannel channel,
  required String phone,
  required String text,
}) {
  return switch (channel) {
    MessageChannel.whatsapp => Uri.https('wa.me', '/${whatsappNumber(phone)}', {
      'text': text,
    }),
    MessageChannel.sms => Uri(
      scheme: 'sms',
      path: phone,
      queryParameters: {'body': text},
    ),
  };
}

class UrlMessageLauncher implements MessageLauncher {
  UrlMessageLauncher({Future<bool> Function(Uri uri)? launch})
    : _launch =
          launch ??
          ((uri) => launchUrl(uri, mode: LaunchMode.externalApplication));

  final Future<bool> Function(Uri uri) _launch;

  @override
  Future<bool> open({
    required MessageChannel channel,
    required String phone,
    required String text,
  }) async {
    try {
      return await _launch(
        messageUri(channel: channel, phone: phone, text: text),
      );
    } catch (_) {
      return false;
    }
  }
}
