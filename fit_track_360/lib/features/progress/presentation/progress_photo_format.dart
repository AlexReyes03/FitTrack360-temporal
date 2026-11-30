/// Meses abreviados en minúsculas (glosario de #254).
const progressMonthAbbreviations = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];

/// Fecha larga de Progreso: «30 nov 2026». La comparación, su detalle y el
/// historial usan este mismo formato.
String formatPhotoDate(DateTime value) {
  final local = value.toLocal();
  return '${local.day} ${progressMonthAbbreviations[local.month - 1]} '
      '${local.year}';
}
