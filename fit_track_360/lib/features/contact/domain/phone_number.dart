/// Número de teléfono normalizado para abrir WhatsApp, SMS o una llamada (O7).
///
/// Solo vive en memoria mientras la pantalla está abierta: no se guarda ni se
/// sube (docs/permisos.md, fila O7).
class PhoneNumber {
  const PhoneNumber._(this.digits);

  /// Lada de país de México; se agrega a los números nacionales.
  static const String mexicoCountryCode = '52';

  static final RegExp _allowedCharacters = RegExp(r'^\+?[\d\s\-().]+$');
  static final RegExp _nonDigits = RegExp(r'\D');

  /// Dígitos con lada de país y sin «+», como los pide `wa.me`
  /// (p. ej. `525512345678`).
  final String digits;

  /// Formato E.164 para `sms:` y `tel:` (p. ej. `+525512345678`).
  String get e164 => '+$digits';

  /// Normaliza lo que escribe la persona o lo que devuelve el selector de
  /// contactos. Devuelve `null` si no es un número válido.
  ///
  /// Reglas para México (+52):
  /// - 10 dígitos nacionales → `+52` + número.
  /// - Prefijos anteriores a 2019 (`044`, `045`, `01`) y el `1` de celular
  ///   tras `+52` se quitan.
  /// - `00` al inicio equivale a `+`.
  ///
  /// Con otra lada de país (`+1…`, `+34…`) se acepta tal cual si tiene de 8 a
  /// 15 dígitos (E.164).
  static PhoneNumber? parse(String input) {
    final text = input.trim();
    if (text.isEmpty || !_allowedCharacters.hasMatch(text)) return null;

    var digits = text.replaceAll(_nonDigits, '');
    var international = text.startsWith('+');
    if (!international && digits.startsWith('00')) {
      digits = digits.substring(2);
      international = true;
    }

    if (international) {
      if (digits.startsWith(mexicoCountryCode)) {
        return _mexican(digits.substring(mexicoCountryCode.length));
      }
      final valid =
          digits.length >= 8 && digits.length <= 15 && !digits.startsWith('0');
      return valid ? PhoneNumber._(digits) : null;
    }

    return _mexican(_withoutNationalPrefix(digits));
  }

  /// Quita los prefijos de marcación nacional o la lada de país escrita sin
  /// «+». Un número de 10 dígitos se queda igual.
  static String _withoutNationalPrefix(String digits) {
    if (digits.length == 13 &&
        (digits.startsWith('044') ||
            digits.startsWith('045') ||
            digits.startsWith('521'))) {
      return digits.substring(3);
    }
    if (digits.length == 12 &&
        (digits.startsWith('01') || digits.startsWith(mexicoCountryCode))) {
      return digits.substring(2);
    }
    return digits;
  }

  static PhoneNumber? _mexican(String national) {
    // «+52 1 55…»: el 1 de celular ya no se marca desde 2019.
    final number = national.length == 11 && national.startsWith('1')
        ? national.substring(1)
        : national;
    if (number.length != 10 || number.startsWith('0')) return null;
    return PhoneNumber._('$mexicoCountryCode$number');
  }

  @override
  bool operator ==(Object other) =>
      other is PhoneNumber && other.digits == digits;

  @override
  int get hashCode => digits.hashCode;

  // Sin toString con el número: evita que acabe en un log.
}
