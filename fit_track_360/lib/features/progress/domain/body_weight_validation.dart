import '../../../core/units/measurement_units.dart';

/// Límites del peso del check-in. El DTO de métricas del API (#179) solo exige
/// un número finito y positivo; el rango 20–500 kg evita capturas absurdas.
class BodyWeightLimits {
  BodyWeightLimits._();

  static const double minKg = 20;
  static const double maxKg = 500;
}

/// Resultado de validar el peso capturado: valor limpio o mensaje de error.
class BodyWeightValidation {
  const BodyWeightValidation._({this.weightKg, this.error});

  final double? weightKg;
  final String? error;

  bool get isValid => weightKg != null;
}

const String kBodyWeightRequiredError =
    'Ingresa tu peso en kg para guardar el check-in.';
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
      error: 'Ingresa tu peso en $symbol para guardar el check-in.',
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
