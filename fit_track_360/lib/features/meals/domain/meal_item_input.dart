import '../../../core/format/app_format.dart';
import 'macros.dart';
import 'meal_item.dart';

/// Campos del formulario de un alimento (captura manual y edición).
enum MealItemField { name, portion, kcal, protein, carbs, fat }

/// Número no negativo escrito por la persona: dígitos con, a lo más, un
/// separador decimal (punto o coma). Rechaza lo que `double.tryParse`
/// aceptaría pero no es una cantidad válida: «350-5», «-1», «1e3», «NaN»,
/// «Infinity», «+5». Devuelve null si el texto no es válido o está vacío.
double? parseNonNegativeNumber(String raw) {
  final text = raw.trim();
  if (!_number.hasMatch(text)) return null;
  return double.tryParse(text.replaceAll(',', '.'));
}

final RegExp _number = RegExp(r'^(\d+([.,]\d*)?|[.,]\d+)$');
final RegExp _negative = RegExp(r'^-\s*(\d+([.,]\d*)?|[.,]\d+)$');

/// Energía esperada según los macros (factores de Atwater 4/4/9 kcal por g)
/// y la tolerancia con la que se aceptan las calorías capturadas.
///
/// La tolerancia es ±[toleranceKcal] kcal o ±[toleranceRatio] del valor
/// esperado, lo que sea mayor. Cubre las diferencias normales de etiquetas y
/// USDA (fibra contada como carbohidrato, factores específicos por alimento,
/// redondeo de la etiqueta) y rechaza errores de captura como 100 g de
/// alimento con 3000 g de carbohidratos y 89 kcal. Decisión en
/// `docs/specs/02-prd.md` (Historia 3, criterio 3).
abstract final class MacroEnergy {
  static const double kcalPerGramProtein = 4;
  static const double kcalPerGramCarbs = 4;
  static const double kcalPerGramFat = 9;

  static const double toleranceKcal = 20;
  static const double toleranceRatio = 0.20;

  static double expectedKcal(Macros macros) =>
      macros.proteinG * kcalPerGramProtein +
      macros.carbsG * kcalPerGramCarbs +
      macros.fatG * kcalPerGramFat;

  static double toleranceFor(double expectedKcal) {
    final relative = expectedKcal * toleranceRatio;
    return relative > toleranceKcal ? relative : toleranceKcal;
  }

  /// true si las calorías caben en la tolerancia. Sin macros capturados
  /// (todos en 0) no hay contra qué comparar y se aceptan.
  static bool isCoherent(Macros macros) {
    final expected = expectedKcal(macros);
    if (expected == 0) return true;
    return (macros.kcal - expected).abs() <= toleranceFor(expected);
  }
}

/// Texto capturado en el formulario de un alimento, tal como lo escribió la
/// persona. Valida sin depender de Flutter para probarlo en dominio.
class MealItemInput {
  const MealItemInput({
    this.name = '',
    this.portion = '',
    this.kcal = '',
    this.protein = '',
    this.carbs = '',
    this.fat = '',
  });

  /// Valores iniciales para editar un alimento guardado.
  factory MealItemInput.fromItem(MealItem item) => MealItemInput(
    name: item.name,
    portion: plainNumber(item.servingG),
    kcal: plainNumber(item.macros.kcal),
    protein: plainNumber(item.macros.proteinG),
    carbs: plainNumber(item.macros.carbsG),
    fat: plainNumber(item.macros.fatG),
  );

  final String name;
  final String portion;
  final String kcal;
  final String protein;
  final String carbs;
  final String fat;

  static const invalidNumber =
      'Escribe un número válido, por ejemplo 150 o 12.5.';
  static const negativeNumber = 'Escribe un número mayor o igual a cero.';

  /// Número para un campo de captura: hasta 2 decimales, sin ceros
  /// sobrantes ni separador de miles (el campo debe poder volver a leerse).
  static String plainNumber(double value) {
    final rounded = double.parse(value.toStringAsFixed(2));
    return rounded == rounded.roundToDouble()
        ? rounded.toInt().toString()
        : rounded.toString();
  }

  MealItemInput copyWith({
    String? name,
    String? portion,
    String? kcal,
    String? protein,
    String? carbs,
    String? fat,
  }) => MealItemInput(
    name: name ?? this.name,
    portion: portion ?? this.portion,
    kcal: kcal ?? this.kcal,
    protein: protein ?? this.protein,
    carbs: carbs ?? this.carbs,
    fat: fat ?? this.fat,
  );

  /// true si algún campo cambió respecto a [other] (ignora espacios).
  bool differsFrom(MealItemInput other) =>
      name.trim() != other.name.trim() ||
      portion.trim() != other.portion.trim() ||
      kcal.trim() != other.kcal.trim() ||
      protein.trim() != other.protein.trim() ||
      carbs.trim() != other.carbs.trim() ||
      fat.trim() != other.fat.trim();

  /// Reglas, en orden:
  /// 1. Nombre, porción y calorías son obligatorios; los macros vacíos
  ///    cuentan como 0 g.
  /// 2. Cada número debe ser no negativo y bien formado
  ///    ([parseNonNegativeNumber]); la porción, mayor que cero.
  /// 3. Proteína + carbohidratos + grasa no puede superar la porción. El
  ///    error va en el macro más grande.
  /// 4. Las calorías deben coincidir con los macros ([MacroEnergy]). Solo se
  ///    revisa si la regla 3 pasó, para no dar dos avisos por el mismo error.
  MealItemCheck validate() {
    final errors = <MealItemField, String>{};
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      errors[MealItemField.name] = 'Escribe el nombre del alimento.';
    }

    double? number(MealItemField field, String raw, {String? requiredMessage}) {
      if (raw.trim().isEmpty) {
        if (requiredMessage == null) return 0;
        errors[field] = requiredMessage;
        return null;
      }
      final value = parseNonNegativeNumber(raw);
      if (value == null) {
        errors[field] = _negative.hasMatch(raw.trim())
            ? negativeNumber
            : invalidNumber;
      }
      return value;
    }

    final portionG = number(
      MealItemField.portion,
      portion,
      requiredMessage: 'Escribe la porción en gramos.',
    );
    if (portionG != null && portionG <= 0) {
      errors[MealItemField.portion] = 'La porción debe ser mayor que cero.';
    }
    final kcalValue = number(
      MealItemField.kcal,
      kcal,
      requiredMessage: 'Escribe las calorías.',
    );
    final proteinG = number(MealItemField.protein, protein);
    final carbsG = number(MealItemField.carbs, carbs);
    final fatG = number(MealItemField.fat, fat);

    if (kcalValue == null ||
        proteinG == null ||
        carbsG == null ||
        fatG == null) {
      return MealItemCheck._(errors, trimmedName, portionG, null);
    }
    final macros = Macros(
      kcal: kcalValue,
      proteinG: proteinG,
      carbsG: carbsG,
      fatG: fatG,
    );

    final macroGrams = proteinG + carbsG + fatG;
    if (portionG != null && portionG > 0 && macroGrams > portionG) {
      final largest = [
        (MealItemField.protein, proteinG),
        (MealItemField.carbs, carbsG),
        (MealItemField.fat, fatG),
      ].reduce((a, b) => b.$2 > a.$2 ? b : a).$1;
      errors[largest] =
          'Proteína, carbohidratos y grasa suman '
          '${AppFormat.grams(macroGrams)} y la porción es de '
          '${AppFormat.grams(portionG)}. Revisa los valores.';
    } else if (!MacroEnergy.isCoherent(macros)) {
      errors[MealItemField.kcal] =
          'Con esos macros serían unas '
          '${AppFormat.kcal(MacroEnergy.expectedKcal(macros))}. '
          'Revisa las calorías o los macros.';
    }
    return MealItemCheck._(errors, trimmedName, portionG, macros);
  }
}

/// Resultado de [MealItemInput.validate]: errores por campo y, si los
/// números se pudieron leer, los valores convertidos.
class MealItemCheck {
  const MealItemCheck._(this.errors, this.name, this.portionG, this.macros);

  final Map<MealItemField, String> errors;
  final String name;
  final double? portionG;
  final Macros? macros;

  bool get isValid => errors.isEmpty;

  String? errorFor(MealItemField field) => errors[field];
}
