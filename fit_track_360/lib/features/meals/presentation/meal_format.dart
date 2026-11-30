import '../../../core/format/app_format.dart';
import '../domain/macros.dart';

/// Hasta una décima, sin ceros sobrantes y con separador de miles es-MX.
String formatAmount(double value) => AppFormat.number(value);

String formatMacros(Macros macros) =>
    '${formatAmount(macros.kcal)} kcal · P ${formatAmount(macros.proteinG)} g'
    ' · C ${formatAmount(macros.carbsG)} g · G ${formatAmount(macros.fatG)} g';
