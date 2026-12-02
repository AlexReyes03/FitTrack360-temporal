import '../../../core/format/app_format.dart';
import '../domain/macros.dart';

/// Hasta una décima, sin ceros sobrantes y con separador de miles es-MX.
String formatAmount(double value) => AppFormat.number(value);

String formatMacros(Macros macros) =>
    '${formatAmount(macros.kcal)} kcal · P ${formatAmount(macros.proteinG)} g'
    ' · C ${formatAmount(macros.carbsG)} g · G ${formatAmount(macros.fatG)} g';

/// Espacio sin salto (U+00A0): mantiene juntos etiqueta, número y unidad.
const String _nbsp = '\u00A0';

/// Macro del resumen diario («Grasa 6 g») con espacios sin salto, para que en
/// pantallas angostas (iPhone SE) la «g» no se vaya sola a la línea siguiente;
/// el salto solo puede caer en los separadores « · ».
String formatMacroAmount(String label, double grams) =>
    '$label$_nbsp${formatAmount(grams)}${_nbsp}g';
