import 'package:fit_track_360/features/contact/domain/phone_number.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PhoneNumber.parse (México +52)', () {
    test('10 dígitos nacionales llevan +52', () {
      expect(PhoneNumber.parse('5512345678')?.e164, '+525512345678');
    });

    test('acepta espacios, guiones, puntos y paréntesis', () {
      expect(PhoneNumber.parse(' (55) 1234-5678 ')?.digits, '525512345678');
      expect(PhoneNumber.parse('55.1234.5678')?.digits, '525512345678');
    });

    test('con +52 y con el 1 de celular anterior a 2019', () {
      expect(PhoneNumber.parse('+52 55 1234 5678')?.digits, '525512345678');
      expect(PhoneNumber.parse('+52 1 55 1234 5678')?.digits, '525512345678');
    });

    test('lada de país sin «+» y prefijo internacional 00', () {
      expect(PhoneNumber.parse('525512345678')?.digits, '525512345678');
      expect(PhoneNumber.parse('5215512345678')?.digits, '525512345678');
      expect(PhoneNumber.parse('00 52 55 1234 5678')?.digits, '525512345678');
    });

    test('quita los prefijos 044, 045 y 01', () {
      expect(PhoneNumber.parse('044 55 1234 5678')?.digits, '525512345678');
      expect(PhoneNumber.parse('045 33 1234 5678')?.digits, '523312345678');
      expect(PhoneNumber.parse('01 81 1234 5678')?.digits, '528112345678');
    });

    test('otra lada de país se respeta (E.164)', () {
      expect(PhoneNumber.parse('+1 (415) 555-2671')?.e164, '+14155552671');
      expect(PhoneNumber.parse('+34 612 345 678')?.digits, '34612345678');
    });

    test('rechaza vacíos, letras y longitudes inválidas', () {
      for (final input in [
        '',
        '   ',
        'abc',
        '55 1234 567a',
        '12345',
        '551234567',
        '55123456789',
        '+52 55 1234',
        '+1234567',
        '+1234567890123456',
        '0512345678',
      ]) {
        expect(PhoneNumber.parse(input), isNull, reason: input);
      }
    });

    test('dos números iguales con distinto formato son iguales', () {
      expect(
        PhoneNumber.parse('55 1234 5678'),
        PhoneNumber.parse('+52 1 55 1234 5678'),
      );
    });
  });
}
