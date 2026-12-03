import 'package:fit_track_360/features/contact/domain/contact_channel.dart';
import 'package:fit_track_360/features/contact/domain/contact_picker.dart';
import 'package:fit_track_360/features/contact/presentation/send_to_contact_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/contact_fakes.dart';

void main() {
  const message = 'Mi progreso en FitTrack360.';

  late FakeContactPicker picker;
  late FakeContactLauncher launcher;
  late FakeMessageSharer sharer;

  SendToContactViewModel buildVm() {
    final vm = SendToContactViewModel(
      message: message,
      picker: picker,
      launcher: launcher,
      sharer: sharer,
    );
    addTearDown(vm.dispose);
    return vm;
  }

  setUp(() {
    picker = FakeContactPicker();
    launcher = FakeContactLauncher();
    sharer = FakeMessageSharer();
  });

  group('pickContact', () {
    test('llena el número y el nombre del contacto elegido', () async {
      picker.selection = const ContactSelection(
        name: 'Ana López',
        phones: ['55 1234 5678'],
      );
      final vm = buildVm();

      await vm.pickContact();

      expect(vm.phoneInput, '55 1234 5678');
      expect(vm.contactName, 'Ana López');
      expect(vm.phoneChoices, isEmpty);
      expect(vm.notice, isNull);
      expect(vm.busy, isFalse);
    });

    test('con varios teléfonos usa el primero y ofrece elegir', () async {
      picker.selection = const ContactSelection(
        name: 'Ana',
        phones: ['55 1111 1111', '55 2222 2222'],
      );
      final vm = buildVm();

      await vm.pickContact();
      expect(vm.phoneInput, '55 1111 1111');
      expect(vm.phoneChoices, ['55 1111 1111', '55 2222 2222']);

      vm.selectPhone('55 2222 2222');
      expect(vm.phoneInput, '55 2222 2222');
      expect(vm.phoneChoices, isEmpty);
    });

    test('cancelar el selector no cambia nada', () async {
      final vm = buildVm()..updatePhone('5512345678');

      await vm.pickContact();

      expect(picker.calls, 1);
      expect(vm.phoneInput, '5512345678');
      expect(vm.notice, isNull);
    });

    test('un contacto sin teléfono pide escribirlo a mano', () async {
      picker.selection = const ContactSelection(name: 'Ana');
      final vm = buildVm();

      await vm.pickContact();

      expect(vm.notice?.message, contactWithoutPhoneMessage);
      expect(vm.notice?.offerShare, isFalse);
      expect(vm.phoneInput, isEmpty);
    });

    test('si el selector falla avisa y deja escribir el número', () async {
      picker.fails = true;
      final vm = buildVm();

      await vm.pickContact();

      expect(vm.notice?.message, contactPickerFailedMessage);
      expect(vm.busy, isFalse);
    });
  });

  test('editar el número a mano deja de mostrar el contacto', () async {
    picker.selection = const ContactSelection(
      name: 'Ana',
      phones: ['5512345678'],
    );
    final vm = buildVm();
    await vm.pickContact();

    vm.updatePhone('5587654321');

    expect(vm.contactName, isNull);
    expect(vm.phoneInput, '5587654321');
  });

  group('send', () {
    test('sin número pide escribirlo y no abre nada', () async {
      final vm = buildVm();

      await vm.send(ContactChannel.whatsapp);

      expect(vm.phoneError, phoneRequiredMessage);
      expect(launcher.opened, isEmpty);
    });

    test('un número inválido muestra el error del campo', () async {
      final vm = buildVm()..updatePhone('12345');

      await vm.send(ContactChannel.sms);

      expect(vm.phoneError, phoneInvalidMessage);
      expect(launcher.opened, isEmpty);
    });

    test('WhatsApp abre wa.me normalizado y sin caer al navegador', () async {
      final vm = buildVm()..updatePhone('55 1234 5678');

      await vm.send(ContactChannel.whatsapp);

      expect(launcher.opened.single.appOnly, isTrue);
      expect(
        launcher.opened.single.uri.toString(),
        startsWith('https://wa.me/525512345678?text='),
      );
      expect(vm.notice, isNull);
      expect(vm.phoneError, isNull);
    });

    test('SMS y llamada abren la app del sistema con +52', () async {
      final vm = buildVm()..updatePhone('5512345678');

      await vm.send(ContactChannel.sms);
      await vm.send(ContactChannel.call);

      expect(launcher.opened.map((e) => e.uri.scheme), ['sms', 'tel']);
      expect(launcher.opened.map((e) => e.appOnly), [false, false]);
      expect(launcher.opened.last.uri.path, '+525512345678');
    });

    test('sin WhatsApp avisa y ofrece Compartir', () async {
      launcher.opens = false;
      final vm = buildVm()..updatePhone('5512345678');

      await vm.send(ContactChannel.whatsapp);

      expect(vm.notice?.message, whatsappUnavailableMessage);
      expect(vm.notice?.offerShare, isTrue);
    });

    test('sin app de SMS avisa y ofrece Compartir', () async {
      launcher.opens = false;
      final vm = buildVm()..updatePhone('5512345678');

      await vm.send(ContactChannel.sms);

      expect(vm.notice?.message, smsUnavailableMessage);
      expect(vm.notice?.offerShare, isTrue);
    });
  });

  group('share', () {
    test('comparte el mensaje sin pedir número', () async {
      final vm = buildVm();

      await vm.share();

      expect(sharer.shared, [message]);
      expect(vm.notice, isNull);
    });

    test('si la hoja falla avisa sin romper', () async {
      sharer.error = StateError('sin plugin');
      final vm = buildVm();

      await vm.share();

      expect(vm.notice?.message, shareFailedMessage);
      expect(vm.busy, isFalse);
    });
  });
}
