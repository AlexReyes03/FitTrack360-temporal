import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';

import '../domain/contact_channel.dart';
import '../domain/contact_launcher.dart';
import '../domain/contact_picker.dart';
import '../domain/message_sharer.dart';
import '../domain/phone_number.dart';

const String contactWithoutPhoneMessage =
    'Ese contacto no tiene número de teléfono. Escríbelo a mano o elige otro.';
const String contactPickerFailedMessage =
    'No se pudieron abrir tus contactos. Escribe el número a mano.';
const String phoneRequiredMessage = 'Escribe un número o elige un contacto.';
const String phoneInvalidMessage =
    'Escribe 10 dígitos o el número con lada de país (+).';
const String whatsappUnavailableMessage =
    'No encontramos WhatsApp en este teléfono. Envía un SMS o usa Compartir.';
const String smsUnavailableMessage =
    'Este dispositivo no puede enviar SMS. Usa WhatsApp o Compartir.';
const String callUnavailableMessage =
    'Este dispositivo no puede hacer llamadas. Envía un mensaje o usa '
    'Compartir.';
const String shareFailedMessage =
    'No se pudo abrir Compartir. Inténtalo de nuevo.';

/// Aviso de la pantalla: [offerShare] agrega la acción «Compartir» (O10)
/// cuando WhatsApp, SMS o Teléfono no están disponibles.
@immutable
class ContactNotice {
  const ContactNotice(this.message, {this.offerShare = false});

  final String message;
  final bool offerShare;
}

/// ViewModel de «Enviar a un contacto» (O7).
///
/// El número solo vive en esta instancia mientras la pantalla está abierta:
/// no se guarda, no se sube y no se registra en logs.
class SendToContactViewModel extends ChangeNotifier {
  SendToContactViewModel({
    required this.message,
    required this._picker,
    required this._launcher,
    required this._sharer,
  });

  /// Resumen del progreso que se prellena en WhatsApp o SMS.
  final String message;

  final ContactPicker _picker;
  final ContactLauncher _launcher;
  final MessageSharer _sharer;

  /// Nombre del contacto elegido; se borra si la persona edita el número.
  String? contactName;

  /// Teléfonos del contacto elegido cuando trae más de uno (iOS devuelve
  /// todos). La vista los ofrece para elegir; [phoneInput] ya tiene el primero.
  List<String> phoneChoices = const [];

  /// Texto del campo «Número de teléfono».
  String phoneInput = '';
  String? phoneError;
  ContactNotice? notice;

  /// Hay un selector, una app o la hoja de compartir abriéndose: evita
  /// dobles toques.
  bool busy = false;

  bool _disposed = false;

  /// Abre el selector de contactos del sistema. Si se cancela no cambia
  /// nada; si falla o el contacto no tiene teléfono, avisa y deja escribir
  /// el número a mano.
  Future<void> pickContact() async {
    if (busy) return;
    _start();
    try {
      final selection = await _picker.pickPhone();
      if (selection == null) return;
      if (selection.phones.isEmpty) {
        notice = const ContactNotice(contactWithoutPhoneMessage);
        return;
      }
      contactName = selection.name;
      phoneChoices = selection.phones.length > 1
          ? List.unmodifiable(selection.phones)
          : const [];
      phoneInput = selection.phones.first;
    } on ContactPickerUnavailableException {
      notice = const ContactNotice(contactPickerFailedMessage);
    } finally {
      _finish();
    }
  }

  /// La persona eligió uno de los [phoneChoices].
  void selectPhone(String phone) {
    phoneInput = phone;
    phoneChoices = const [];
    phoneError = null;
    _notify();
  }

  /// La persona escribió en el campo: el número deja de ser el del contacto.
  void updatePhone(String text) {
    if (text == phoneInput) return;
    phoneInput = text;
    contactName = null;
    phoneChoices = const [];
    phoneError = null;
    _notify();
  }

  /// Abre WhatsApp, Mensajes o Teléfono con el número y [message]. La
  /// persona confirma el envío en esa app.
  Future<void> send(ContactChannel channel) async {
    if (busy) return;
    final phone = PhoneNumber.parse(phoneInput);
    if (phone == null) {
      phoneError = phoneInput.trim().isEmpty
          ? phoneRequiredMessage
          : phoneInvalidMessage;
      notice = null;
      _notify();
      return;
    }
    _start();
    try {
      final opened = await _launcher.open(
        contactUri(channel, phone, message),
        appOnly: channel == ContactChannel.whatsapp,
      );
      if (!opened) {
        notice = ContactNotice(switch (channel) {
          ContactChannel.whatsapp => whatsappUnavailableMessage,
          ContactChannel.sms => smsUnavailableMessage,
          ContactChannel.call => callUnavailableMessage,
        }, offerShare: true);
      }
    } finally {
      _finish();
    }
  }

  /// Comparte [message] con la hoja del sistema (O10). No necesita número.
  Future<void> share({Rect? origin}) async {
    if (busy) return;
    _start();
    try {
      await _sharer.shareText(message, origin: origin);
    } catch (_) {
      notice = const ContactNotice(shareFailedMessage);
    } finally {
      _finish();
    }
  }

  void _start() {
    busy = true;
    notice = null;
    phoneError = null;
    _notify();
  }

  void _finish() {
    busy = false;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
