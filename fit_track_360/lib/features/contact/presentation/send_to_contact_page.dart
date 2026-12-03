import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../design_system/components/glass_bottom_sheet.dart';
import '../../../design_system/components/glass_surface.dart';
import '../../../design_system/components/page_header.dart';
import '../../../design_system/components/primary_button.dart';
import '../../../design_system/components/secondary_button.dart';
import '../../../design_system/components/status_banner.dart';
import '../../../design_system/components/text_link.dart';
import '../../../design_system/templates/app_scaffold_template.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_radii.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../../design_system/tokens/app_typography.dart';
import '../../../design_system/widgets/ds_text_field.dart';
import '../data/share_plus_message_sharer.dart';
import '../data/system_contact_picker_service.dart';
import '../data/url_contact_launcher.dart';
import '../domain/contact_channel.dart';
import '../domain/contact_launcher.dart';
import '../domain/contact_picker.dart';
import '../domain/message_sharer.dart';
import 'send_to_contact_view_model.dart';

/// «Enviar a un contacto» (O7): elige un contacto con el selector del sistema
/// o escribe el número, y abre WhatsApp, Mensajes o Teléfono con [message]
/// prellenado. Sin `READ_CONTACTS` ni `CALL_PHONE`: la persona confirma el
/// envío en la app del sistema.
class SendToContactPage extends StatefulWidget {
  const SendToContactPage({
    super.key,
    required this.message,
    this.picker,
    this.launcher,
    this.sharer,
  });

  /// Resumen que se envía (lo arma la pantalla de origen).
  final String message;

  /// Servicios del dispositivo; inyectables en pruebas.
  final ContactPicker? picker;
  final ContactLauncher? launcher;
  final MessageSharer? sharer;

  @override
  State<SendToContactPage> createState() => _SendToContactPageState();
}

class _SendToContactPageState extends State<SendToContactPage> {
  late final SendToContactViewModel _vm;
  final _phoneController = TextEditingController();
  final _shareKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _vm = SendToContactViewModel(
      message: widget.message,
      picker: widget.picker ?? SystemContactPickerService(),
      launcher: widget.launcher ?? const UrlContactLauncher(),
      sharer: widget.sharer ?? SharePlusMessageSharer(),
    );
    _vm.addListener(_syncPhoneField);
  }

  @override
  void dispose() {
    _vm.removeListener(_syncPhoneField);
    _vm.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  /// El número que llega del selector se refleja en el campo.
  void _syncPhoneField() {
    if (_phoneController.text != _vm.phoneInput) {
      _phoneController.text = _vm.phoneInput;
    }
  }

  Future<void> _pickContact() async {
    await _vm.pickContact();
    if (!mounted || _vm.phoneChoices.isEmpty) return;
    final phone = await showGlassBottomSheet<String>(
      context: context,
      title: 'Elige un número',
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final choice in _vm.phoneChoices)
            GlassSheetAction(
              icon: Icons.phone_outlined,
              label: choice,
              onTap: () => Navigator.pop(sheetContext, choice),
            ),
        ],
      ),
    );
    // Si se cierra sin elegir, se queda el primer número.
    if (phone != null) _vm.selectPhone(phone);
  }

  /// Rectángulo global del botón «Compartir» (ancla de la hoja en iPad).
  Rect? _shareOrigin() {
    final box = _shareKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  void _share() => _vm.share(origin: _shareOrigin());

  @override
  Widget build(BuildContext context) {
    return AppScaffoldTemplate(
      header: PageHeader(
        title: 'Enviar a un contacto',
        onBackFallback: () => context.go('/app/progreso'),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSpacing.contentMaxWidth,
            ),
            child: ListenableBuilder(
              listenable: _vm,
              // Pantalla corta: se construye completa para que el aviso y
              // los botones existan aunque queden bajo el teclado.
              builder: (context, _) => SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  AppSpacing.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _body(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _body() {
    final busy = _vm.busy;
    final notice = _vm.notice;
    return [
      Text(
        'Elige un contacto o escribe su número. Solo lo usamos para abrir '
        'WhatsApp, Mensajes o Teléfono: no se guarda ni se sube. Tú confirmas '
        'el envío en esa app.',
        style: AppTypography.body.copyWith(color: AppColors.textSecondary),
      ),
      const SizedBox(height: AppSpacing.sectionGap),
      _Section(
        title: 'Contacto',
        children: [
          SecondaryButton(
            key: const Key('contact-pick-button'),
            label: 'Elegir contacto',
            icon: Icons.contacts_outlined,
            expand: true,
            onPressed: busy ? null : _pickContact,
          ),
          if (_vm.contactName case final name?) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Para: $name',
              key: const Key('contact-name'),
              style: AppTypography.label.copyWith(color: AppColors.textPrimary),
            ),
          ],
          const SizedBox(height: AppSpacing.base),
          DsTextField(
            key: const Key('contact-phone-field'),
            controller: _phoneController,
            label: 'Número de teléfono',
            hint: 'Ej. 55 1234 5678',
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            autocorrect: false,
            enableSuggestions: false,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[\d\s+\-().]')),
            ],
            errorText: _vm.phoneError,
            onChanged: _vm.updatePhone,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Si no tiene lada de país, usamos la de México (+52).',
            style: AppTypography.caption,
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.sectionGap),
      _Section(
        title: 'Mensaje',
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.glassTileFill,
              borderRadius: BorderRadius.circular(AppRadii.option),
              border: Border.all(color: AppColors.glassDivider),
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Text(
                _vm.message,
                key: const Key('contact-message-preview'),
                style: AppTypography.body,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Podrás editarlo antes de enviarlo.',
            style: AppTypography.caption,
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
      PrimaryButton(
        key: const Key('contact-whatsapp-button'),
        label: 'Enviar por WhatsApp',
        onPressed: busy ? null : () => _vm.send(ContactChannel.whatsapp),
      ),
      const SizedBox(height: AppSpacing.sm),
      Row(
        children: [
          Expanded(
            child: SecondaryButton(
              key: const Key('contact-sms-button'),
              label: 'Enviar SMS',
              icon: Icons.sms_outlined,
              expand: true,
              onPressed: busy ? null : () => _vm.send(ContactChannel.sms),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: SecondaryButton(
              key: const Key('contact-call-button'),
              label: 'Llamar',
              icon: Icons.call_outlined,
              expand: true,
              onPressed: busy ? null : () => _vm.send(ContactChannel.call),
            ),
          ),
        ],
      ),
      if (notice != null) ...[
        const SizedBox(height: AppSpacing.base),
        StatusBanner(
          key: const Key('contact-notice'),
          variant: StatusBannerVariant.warning,
          message: notice.message,
          action: notice.offerShare
              ? SecondaryButton(
                  label: 'Compartir',
                  icon: Icons.ios_share,
                  size: SecondaryButtonSize.compact,
                  onPressed: busy ? null : _share,
                )
              : null,
        ),
      ],
      const SizedBox(height: AppSpacing.sm),
      Center(
        child: KeyedSubtree(
          key: _shareKey,
          child: TextLink(
            label: 'Compartir de otra forma',
            onPressed: busy ? null : _share,
          ),
        ),
      ),
    ];
  }
}

/// Tarjeta glass con título de sección, como las de Progreso.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      padding: const EdgeInsets.all(AppSpacing.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: AppTypography.sectionTitle),
          ),
          const SizedBox(height: AppSpacing.sm),
          ...children,
        ],
      ),
    );
  }
}
