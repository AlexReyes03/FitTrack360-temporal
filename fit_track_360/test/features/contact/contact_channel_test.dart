import 'package:fit_track_360/features/contact/domain/contact_channel.dart';
import 'package:fit_track_360/features/contact/domain/phone_number.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final phone = PhoneNumber.parse('55 1234 5678')!;
  const message = 'Mi progreso: −1.4 kg. ¡Vamos!';

  test('WhatsApp usa https://wa.me/ con dígitos sin «+» y el texto', () {
    final uri = contactUri(ContactChannel.whatsapp, phone, message);
    expect(uri.scheme, 'https');
    expect(uri.host, 'wa.me');
    expect(uri.path, '/525512345678');
    expect(uri.queryParameters['text'], message);
    // Espacios como %20: algunas apps muestran el «+» literal.
    expect(uri.toString(), isNot(contains('+')));
  });

  test('SMS usa sms: con E.164 y el cuerpo prellenado', () {
    final uri = contactUri(ContactChannel.sms, phone, message);
    expect(uri.scheme, 'sms');
    expect(uri.path, '+525512345678');
    expect(uri.queryParameters['body'], message);
    expect(uri.query, isNot(contains('+')));
  });

  test('Llamar usa tel: solo con el número (abre el marcador)', () {
    final uri = contactUri(ContactChannel.call, phone, message);
    expect(uri.toString(), 'tel:+525512345678');
  });
}
