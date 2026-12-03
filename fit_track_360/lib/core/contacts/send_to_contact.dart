import 'package:flutter/material.dart';

import '../../design_system/components/app_snack_bar.dart';
import '../../design_system/components/glass_bottom_sheet.dart';
import '../../design_system/components/glass_dialog.dart';
import '../../design_system/components/primary_button.dart';
import '../../design_system/components/secondary_button.dart';
import '../../design_system/components/status_banner.dart';
import '../../design_system/widgets/ds_text_field.dart';
import 'contact_messaging.dart';

enum _PhoneSource { contacts, manual }

/// O7: elegir un contacto con el selector del sistema (o escribir el número)
/// y abrir WhatsApp o Mensajes con [text]. La persona confirma el envío en la
/// app del sistema. El número no se guarda ni se sube.
///
/// Devuelve `true` si se abrió la app de mensajes.
Future<bool> sendTextToContact(
  BuildContext context, {
  required String text,
  required ContactPicker picker,
  required MessageLauncher launcher,
}) async {
  final source = await showGlassBottomSheet<_PhoneSource>(
    context: context,
    title: 'Enviar a un contacto',
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassSheetAction(
          icon: Icons.contacts_outlined,
          label: 'Elegir de mis contactos',
          onTap: () => Navigator.pop(sheetContext, _PhoneSource.contacts),
        ),
        GlassSheetAction(
          icon: Icons.dialpad_rounded,
          label: 'Escribir un número',
          onTap: () => Navigator.pop(sheetContext, _PhoneSource.manual),
        ),
      ],
    ),
  );
  if (source == null || !context.mounted) return false;

  String? phone;
  var name = '';
  if (source == _PhoneSource.contacts) {
    try {
      final contact = await picker.pickPhone();
      if (contact == null) return false;
      phone = normalizePhone(contact.phone);
      name = contact.name;
    } on ContactPickerUnavailable {
      if (!context.mounted) return false;
      _warn(
        context,
        'No se pudo abrir tus contactos. Escribe el número o usa «Compartir».',
      );
    }
    if (!context.mounted) return false;
    if (phone == null && source == _PhoneSource.contacts) {
      phone = await _askPhone(context);
    }
  } else {
    phone = await _askPhone(context);
  }
  if (phone == null || !context.mounted) return false;

  final channel = await showGlassBottomSheet<MessageChannel>(
    context: context,
    title: name.isEmpty ? 'Enviar a $phone' : 'Enviar a $name',
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassSheetAction(
          icon: Icons.chat_outlined,
          label: 'WhatsApp',
          onTap: () => Navigator.pop(sheetContext, MessageChannel.whatsapp),
        ),
        GlassSheetAction(
          icon: Icons.sms_outlined,
          label: 'Mensaje de texto (SMS)',
          onTap: () => Navigator.pop(sheetContext, MessageChannel.sms),
        ),
      ],
    ),
  );
  if (channel == null || !context.mounted) return false;

  final opened = await launcher.open(
    channel: channel,
    phone: phone,
    text: text,
  );
  if (!opened && context.mounted) {
    _warn(
      context,
      channel == MessageChannel.whatsapp
          ? 'No se pudo abrir WhatsApp. Prueba con SMS o usa «Compartir».'
          : 'No se pudo abrir Mensajes. Prueba con WhatsApp o usa «Compartir».',
    );
  }
  return opened;
}

void _warn(BuildContext context, String message) {
  showAppSnackBar(
    context,
    message: message,
    variant: StatusBannerVariant.warning,
  );
}

/// Alternativa sin selector: escribir el número a mano.
Future<String?> _askPhone(BuildContext context) {
  return showGlassDialog<String>(
    context: context,
    builder: (_) => const _PhoneDialog(),
  );
}

class _PhoneDialog extends StatefulWidget {
  const _PhoneDialog();

  @override
  State<_PhoneDialog> createState() => _PhoneDialogState();
}

class _PhoneDialogState extends State<_PhoneDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final phone = normalizePhone(_controller.text);
    if (phone == null) {
      setState(() => _error = 'Escribe un número de 10 dígitos o con lada.');
      return;
    }
    Navigator.of(context).pop(phone);
  }

  @override
  Widget build(BuildContext context) {
    return GlassDialog(
      title: 'Escribe el número',
      message: 'Solo lo usamos para abrir la app de mensajes; no se guarda.',
      content: DsTextField(
        key: const Key('send-contact-phone'),
        controller: _controller,
        label: 'Teléfono',
        hint: 'Ej. 7771234567',
        keyboardType: TextInputType.phone,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        errorText: _error,
        autofillHints: const [AutofillHints.telephoneNumber],
      ),
      actions: [
        PrimaryButton(label: 'Continuar', onPressed: _submit),
        SecondaryButton(
          label: 'Cancelar',
          expand: true,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
