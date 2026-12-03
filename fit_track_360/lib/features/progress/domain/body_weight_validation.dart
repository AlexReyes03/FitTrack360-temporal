import '../../../core/units/measurement_units.dart';

/// Límites del peso de la medición. El DTO de métricas del API (#179) solo exige
/// un número finito y positivo; el rango 20–500 kg evita capturas absurdas.
class BodyWeightLimits {
  BodyWeightLimits._();

  static const double minKg = 20;
  static const double maxKg = 500;
}

/// Cotas de las medidas opcionales de la medición, iguales a las del API
/// (`BODY_METRIC_LIMITS` en `fit_track_api/src/common/validation/
/// training-limits.ts`, AUD-08). Se validan antes de enviar para mostrar el
/// error en el campo y no el genérico del servidor.
class BodyMetricLimits {
  BodyMetricLimits._();

  static const double maxBodyFatPercent = 100;
  static const double maxWaistCm = 300;
}

/// Resultado de validar una medida opcional: vacía (`value` y `error` null),
/// valor limpio o mensaje de error.
typedef OptionalMetricValidation = ({double? value, String? error});

const String kBodyFatInvalidError = 'Ingresa un valor entre 0 y 100.';
const String kWaistInvalidError =
    'Ingresa una cintura mayor a 0 y de hasta 300 cm.';

/// Resultado de validar el peso capturado: valor limpio o mensaje de error.
class BodyWeightValidation {
  const BodyWeightValidation._({this.weightKg, this.error});

  final double? weightKg;
  final String? error;

  bool get isValid => weightKg != null;
}

const String kBodyWeightRequiredError =
    'Ingresa tu peso en kg para guardar la medición.';
const String kBodyWeightInvalidError =
    'Ingresa un peso válido entre 20 y 500 kg.';

final RegExp _decimal = RegExp(r'^\d+([.,]\d+)?$');

/// Valida el peso capturado en la unidad elegida (kg o lb) y lo devuelve en
/// kg (2 decimales) para el API. El rango 20–500 kg se aplica ya convertido;
/// los mensajes muestran la unidad y los límites del usuario.
BodyWeightValidation validateBodyWeight(String input, MeasurementUnits units) {
  if (units.weight == WeightUnit.kg) return validateBodyWeightKg(input);
  final text = input.trim();
  final symbol = units.weightSymbol;
  if (text.isEmpty) {
    return BodyWeightValidation._(
      error: 'Ingresa tu peso en $symbol para guardar la medición.',
    );
  }
  final weightKg = _decimal.hasMatch(text) ? units.parseWeightToKg(text) : null;
  if (weightKg == null ||
      weightKg < BodyWeightLimits.minKg ||
      weightKg > BodyWeightLimits.maxKg) {
    final min = units.weightNumber(BodyWeightLimits.minKg, trimZero: true);
    final max = units.weightNumber(BodyWeightLimits.maxKg, trimZero: true);
    return BodyWeightValidation._(
      error: 'Ingresa un peso válido entre $min y $max $symbol.',
    );
  }
  return BodyWeightValidation._(weightKg: weightKg);
}

/// Acepta punto o coma decimal (`74.2` / `74,2`).
BodyWeightValidation validateBodyWeightKg(String input) {
  final text = input.trim();
  if (text.isEmpty) {
    return const BodyWeightValidation._(error: kBodyWeightRequiredError);
  }
  if (!_decimal.hasMatch(text)) {
    return const BodyWeightValidation._(error: kBodyWeightInvalidError);
  }
  final value = double.tryParse(text.replaceAll(',', '.'));
  if (value == null ||
      !value.isFinite ||
      value < BodyWeightLimits.minKg ||
      value > BodyWeightLimits.maxKg) {
    return const BodyWeightValidation._(error: kBodyWeightInvalidError);
  }
  return BodyWeightValidation._(weightKg: value);
}

/// Grasa corporal opcional: de 0 a 100 %.
OptionalMetricValidation validateBodyFatPercent(String input) {
  final value = _parseOptional(input);
  if (value == null) return (value: null, error: null);
  if (value.isNaN || value < 0 || value > BodyMetricLimits.maxBodyFatPercent) {
    return (value: null, error: kBodyFatInvalidError);
  }
  return (value: value, error: null);
}

/// Cintura opcional en cm: mayor a 0 y hasta 300 cm (el API rechaza más).
OptionalMetricValidation validateWaistCm(String input) {
  final value = _parseOptional(input);
  if (value == null) return (value: null, error: null);
  if (value.isNaN || value <= 0 || value > BodyMetricLimits.maxWaistCm) {
    return (value: null, error: kWaistInvalidError);
  }
  return (value: value, error: null);
}

/// Null si el campo está vacío; NaN si no es un número decimal válido.
double? _parseOptional(String input) {
  final text = input.trim();
  if (text.isEmpty) return null;
  if (!_decimal.hasMatch(text)) return double.nan;
  final value = double.tryParse(text.replaceAll(',', '.'));
  return value == null || !value.isFinite ? double.nan : value;
}
