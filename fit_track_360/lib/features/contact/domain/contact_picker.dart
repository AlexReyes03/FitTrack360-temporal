/// Contacto elegido en el selector del sistema: nombre y teléfonos tal como
/// los devuelve la plataforma (sin normalizar).
class ContactSelection {
  const ContactSelection({this.name, this.phones = const []});

  final String? name;
  final List<String> phones;
}

/// El selector de contactos del sistema no se pudo abrir o falló al leer la
/// selección. Quien llama ofrece escribir el número a mano.
class ContactPickerUnavailableException implements Exception {
  const ContactPickerUnavailableException();
}

/// Selector de contactos del sistema (O7), sin permiso de contactos: Android
/// `ACTION_PICK` sobre teléfonos e iOS `CNContactPickerViewController`. La app
/// solo recibe el contacto que la persona elige.
///
/// La implementación con `system_contact_picker` vive en
/// `data/system_contact_picker_service.dart`.
abstract class ContactPicker {
  /// Abre el selector. Devuelve `null` si la persona lo cierra sin elegir y
  /// lanza [ContactPickerUnavailableException] si no se pudo abrir.
  Future<ContactSelection?> pickPhone();
}
