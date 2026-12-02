/// Unidades de medida elegidas por el usuario (value object de dominio).
///
/// El API guarda siempre en métrico (kg, km). Este tipo solo convierte para
/// mostrar y para capturar:
/// - Mostrar: kg/km → unidad elegida, redondeo «mitad lejos de cero» a 1
///   decimal en peso y 2 en distancia.
/// - Capturar: unidad elegida → kg con 2 decimales y km con 3 (metros), para
///   que el valor guardado vuelva a mostrarse igual que se capturó.
library;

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

  /// Decimales con que se guarda un peso capturado (kg).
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

  /// Convierte un peso capturado en la unidad elegida a kg (2 decimales).
  double weightToKg(double value) => roundTo(
    weight == WeightUnit.lb ? value * kgPerLb : value,
    storedWeightDecimals,
  );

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

  /// Texto inicial de un campo de peso en la unidad elegida: hasta 2
  /// decimales, sin ceros sobrantes (`60`, `62.5`, `132.28`). Con 2 decimales
  /// el error es < 0.003 kg, así que [parseWeightToKg] devuelve exactamente
  /// el kg guardado (2 decimales) aunque la persona no toque el campo.
  String weightInput(double kg) => inputNumber(weightFromKg(kg));

  /// Paso de los botones −/+ del peso: 2.5 kg o 5 lb (discos habituales).
  double get weightStep => weight == WeightUnit.lb ? 5 : 2.5;

  /// Máximo capturable en la unidad elegida sin rebasar [maxKg]: 1 decimal
  /// redondeado hacia abajo (1000 kg → `1000` kg o `2204.6` lb), para que el
  /// valor que anuncia el mensaje de error siempre se acepte.
  double maxWeightInput(double maxKg) =>
      (weightFromKg(maxKg) * 10).floor() / 10;

  /// [maxWeightInput] como texto, sin «.0» en enteros (`1000`, `2204.6`).
  String maxWeightInputText(double maxKg) => inputNumber(maxWeightInput(maxKg));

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

  /// Diferencia de peso con signo (p. ej. `+0.4 kg`, `-2.2 lb`, `0.0 kg`).
  String formatWeightDelta(double deltaKg, {int decimals = 1}) {
    final rounded = roundTo(weightFromKg(deltaKg), decimals);
    final sign = rounded > 0 ? '+' : '';
    return '$sign${rounded.toStringAsFixed(decimals)} $weightSymbol';
  }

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
