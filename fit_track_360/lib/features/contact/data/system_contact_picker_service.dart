import 'package:flutter/services.dart';
import 'package:system_contact_picker/system_contact_picker.dart';

import '../domain/contact_picker.dart';

/// [ContactPicker] sobre `system_contact_picker` (O7).
///
/// Pide solo nombre y teléfono, la combinación que el selector de Android 9–16
/// (`ACTION_PICK` sobre `CommonDataKinds.Phone`) devuelve sin
/// `READ_CONTACTS`. En iOS usa `CNContactPickerViewController` y solo habilita
/// contactos con teléfono. El paquete no declara permisos.
class SystemContactPickerService implements ContactPicker {
  SystemContactPickerService({SystemContactPicker? picker})
    : _picker = picker ?? const SystemContactPicker();

  final SystemContactPicker _picker;

  static const _fields = {ContactField.name, ContactField.phone};

  @override
  Future<ContactSelection?> pickPhone() async {
    final PickedContact? contact;
    try {
      contact = await _picker.pickContact(fields: _fields);
    } on PlatformException {
      throw const ContactPickerUnavailableException();
    } on MissingPluginException {
      throw const ContactPickerUnavailableException();
    }
    if (contact == null) return null;
    final name = contact.displayName.trim();
    return ContactSelection(
      name: name.isEmpty ? null : name,
      phones: [
        for (final phone in contact.phones)
          if (phone.value.trim().isNotEmpty) phone.value.trim(),
      ],
    );
  }
}
