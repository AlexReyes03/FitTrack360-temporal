/// Unidades de medida elegidas por el usuario (value object de dominio).
///
/// El API guarda siempre en métrico (kg, km). Este tipo solo convierte para
/// mostrar y para capturar:
/// - Mostrar: kg/km → unidad elegida, redondeo «mitad lejos de cero» a 1
///   decimal en peso y 2 en distancia.
/// - Capturar: en kg se guarda lo escrito (2 decimales); en lb se guarda la
///   conversión exacta a kg, SIN redondear, para que el único redondeo sea el
///   de presentación (180 lb → 81.6466 kg → `81.6 kg` y `180.0 lb`; guardar
///   81.65 y volver a redondear daba `81.7 kg`). Distancia: km con 3 decimales.
/// - Campos precargados: se muestran con el redondeo de presentación y, si no
///   se tocan, se guarda el kg original (`weightInputToKg`).
library;

import '../format/app_format.dart';

enum WeightUnit {
  kg('kg'),
  lb('lb');

  const WeightUnit(this.symbol);

  final String symbol;
}

enum DistanceUnit {
  km('km'),
  mi('mi');

  const DistanceUnit(this.symbol);

  final String symbol;
}

class MeasurementUnits {
  const MeasurementUnits({
    this.weight = WeightUnit.kg,
    this.distance = DistanceUnit.km,
  });

  /// Valor por defecto mientras no se conoce la preferencia del perfil.
  static const metric = MeasurementUnits();

  /// Definición exacta de la libra avoirdupois.
  static const double kgPerLb = 0.45359237;

  /// Definición exacta de la milla terrestre internacional.
  static const double kmPerMi = 1.609344;

  /// Decimales con que se guarda un peso capturado directamente en kg. Lo
  /// capturado en lb se convierte sin redondear (ver cabecera).
  static const int storedWeightDecimals = 2;

  /// Decimales con que se guarda una distancia capturada (km).
  static const int storedDistanceDecimals = 3;

  final WeightUnit weight;
  final DistanceUnit distance;

  String get weightSymbol => weight.symbol;
  String get distanceSymbol => distance.symbol;

  // --- Conversión sin redondeo -------------------------------------------

  double weightFromKg(double kg) => weight == WeightUnit.lb ? kg / kgPerLb : kg;

  double distanceFromKm(double km) =>
      distance == DistanceUnit.mi ? km / kmPerMi : km;

  // --- Captura: unidad elegida → métrico redondeado ----------------------

  /// Convierte un peso capturado en la unidad elegida a kg: en kg con 2
  /// decimales; en lb la conversión exacta, sin redondeo intermedio, para no
  /// redondear dos veces al mostrar.
  double weightToKg(double value) => weight == WeightUnit.lb
      ? value * kgPerLb
      : roundTo(value, storedWeightDecimals);

  /// Convierte una distancia capturada en la unidad elegida a km (3 decimales).
  double distanceToKm(double value) => roundTo(
    distance == DistanceUnit.mi ? value * kmPerMi : value,
    storedDistanceDecimals,
  );

  /// Lee texto del usuario (coma o punto) en la unidad elegida y lo devuelve
  /// en kg; null si está vacío o no es un número finito.
  double? parseWeightToKg(String input) {
    final value = _parse(input);
    return value == null ? null : weightToKg(value);
  }

  /// Igual que [parseWeightToKg] para distancias (devuelve km).
  double? parseDistanceToKm(String input) {
    final value = _parse(input);
    return value == null ? null : distanceToKm(value);
  }

  // --- Campos editables (captura de series) -------------------------------

  /// Texto inicial de un campo de peso en la unidad elegida, con el mismo
  /// redondeo de presentación que [formatWeight] (1 decimal, sin «.0» en
  /// enteros): `60`, `62.5`, `132.3`. Así el campo y «Anterior» muestran lo
  /// mismo. El kg guardado no se pierde: [weightInputToKg] lo devuelve tal
  /// cual mientras la persona no cambie el texto.
  String weightInput(double kg) => weightNumber(kg, trimZero: true);

  /// Kg de un campo de peso: si el texto sigue siendo el precargado para
  /// [originalKg] devuelve ese kg con su precisión; si cambió, convierte lo
  /// escrito ([parseWeightToKg]). Null si está vacío o no es un número.
  double? weightInputToKg(String input, {double? originalKg}) {
    if (originalKg != null && input.trim() == weightInput(originalKg)) {
      return originalKg;
    }
    return parseWeightToKg(input);
  }

  /// Paso de los botones −/+ del peso: 2.5 kg o 5 lb (discos habituales).
  double get weightStep => weight == WeightUnit.lb ? 5 : 2.5;

  /// Máximo capturable en la unidad elegida sin rebasar [maxKg]: 1 decimal
  /// redondeado hacia abajo (1000 kg → `1000` kg o `2204.6` lb), para que el
  /// valor que anuncia el mensaje de error siempre se acepte.
  double maxWeightInput(double maxKg) =>
      (weightFromKg(maxKg) * 10).floor() / 10;

  /// [maxWeightInput] como texto, sin «.0» en enteros (`1000`, `2204.6`).
  String maxWeightInputText(double maxKg) => inputNumber(maxWeightInput(maxKg));

  /// [maxWeightInput] para mensajes, con coma de miles y símbolo:
  /// `1,000 kg`, `2,204.6 lb` (glosario, QA-13).
  String maxWeightLabel(double maxKg) =>
      '${_groupThousands(maxWeightInputText(maxKg))} $weightSymbol';

  // --- Presentación -------------------------------------------------------

  /// Número del peso en la unidad elegida, sin símbolo (p. ej. `155.4`).
  /// Con [trimZero] los enteros se muestran sin «.0».
  String weightNumber(double kg, {int decimals = 1, bool trimZero = false}) =>
      _fixed(weightFromKg(kg), decimals, trimZero: trimZero);

  /// Peso con símbolo (p. ej. `70.5 kg` o `155.4 lb`).
  /// Los miles llevan coma, como `AppFormat.number` (QA-11): `1,000,800 kg`.
  String formatWeight(double kg, {int decimals = 1, bool trimZero = false}) =>
      '${_groupThousands(weightNumber(kg, decimals: decimals, trimZero: trimZero))} '
      '$weightSymbol';

  /// Diferencia de peso con signo (glosario, QA-13): `+0.4 kg`, `−2.2 lb`
  /// con el menos tipográfico, `0 kg` sin decimal sobrante ni signo y miles
  /// con coma.
  String formatWeightDelta(double deltaKg, {int decimals = 1}) {
    final rounded = roundTo(weightFromKg(deltaKg), decimals);
    final text = _groupThousands(
      _fixed(rounded.abs(), decimals, trimZero: true),
    );
    return '${AppFormat.signOf(rounded)}$text $weightSymbol';
  }

  /// Volumen en la unidad elegida a partir de pares (kg de la serie, reps).
  /// Cada serie aporta su peso redondeado como se muestra (1 decimal) × reps;
  /// las series sin peso no suman. Ver la regla en la cabecera del archivo.
  double weightVolume(Iterable<(double?, int)> sets) {
    var total = 0.0;
    for (final (kg, reps) in sets) {
      if (kg == null) continue;
      total += roundTo(weightFromKg(kg), 1) * reps;
    }
    return roundTo(total, 1);
  }

  /// Volumen ya expresado en la unidad elegida ([weightVolume]) con símbolo:
  /// 1 decimal, sin «.0» en enteros y miles con coma como [formatWeight]
  /// (`1,764 lb`, `62.5 kg`).
  String formatWeightVolume(double volume) =>
      '${_groupThousands(_fixed(volume, 1, trimZero: true))} $weightSymbol';

  /// Número de la distancia en la unidad elegida, sin símbolo.
  String distanceNumber(double km, {int decimals = 2}) =>
      _fixed(distanceFromKm(km), decimals);

  /// Distancia con símbolo (p. ej. `5.00 km` o `3.11 mi`).
  String formatDistance(double km, {int decimals = 2}) =>
      '${distanceNumber(km, decimals: decimals)} $distanceSymbol';

  /// Redondeo explícito «mitad lejos de cero» (`double.round`), sin «-0».
  static double roundTo(double value, int decimals) {
    var factor = 1.0;
    for (var i = 0; i < decimals; i++) {
      factor *= 10;
    }
    final rounded = (value * factor).round() / factor;
    return rounded == 0 ? 0.0 : rounded;
  }

  /// Número para un campo editable: hasta 2 decimales, sin ceros sobrantes
  /// (`60`, `62.5`, `132.28`).
  static String inputNumber(double value) =>
      roundTo(value, 2).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

  static String _fixed(double value, int decimals, {bool trimZero = false}) {
    final rounded = roundTo(value, decimals);
    if (trimZero && rounded == rounded.roundToDouble()) {
      return rounded.toStringAsFixed(0);
    }
    return rounded.toStringAsFixed(decimals);
  }

  /// Coma de miles en la parte entera (glosario es-MX, igual que
  /// `AppFormat.number`). Solo para mostrar: los campos editables no la
  /// llevan porque [_parse] lee la coma como punto decimal.
  static String _groupThousands(String number) {
    final dot = number.indexOf('.');
    final integer = dot < 0 ? number : number.substring(0, dot);
    final rest = dot < 0 ? '' : number.substring(dot);
    final grouped = integer.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return '$grouped$rest';
  }

  static double? _parse(String input) {
    final text = input.trim().replaceAll(',', '.');
    if (text.isEmpty) return null;
    final value = double.tryParse(text);
    return value != null && value.isFinite ? value : null;
  }

  @override
  bool operator ==(Object other) =>
      other is MeasurementUnits &&
      other.weight == weight &&
      other.distance == distance;

  @override
  int get hashCode => Object.hash(weight, distance);

  @override
  String toString() => 'MeasurementUnits(${weight.name}, ${distance.name})';
}
