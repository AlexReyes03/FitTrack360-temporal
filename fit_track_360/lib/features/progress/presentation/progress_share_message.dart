import 'state/progress_view_state.dart';

/// Invitación genérica cuando aún no hay mediciones en el rango.
const String progressShareFallbackMessage =
    'Estoy registrando mi progreso en FitTrack360.';

/// Texto que se prellena al enviar el progreso a un contacto (O7) o al
/// compartirlo (O10). Usa las unidades de [chart] y el rango elegido; sin
/// mediciones en el rango envía una invitación genérica.
String progressShareMessage({
  required ProgressRange range,
  ProgressChartData? chart,
}) {
  if (chart == null || chart.points.isEmpty) {
    return progressShareFallbackMessage;
  }
  final units = chart.units;
  final period = range.description.toLowerCase();
  final current = units.formatWeight(chart.currentWeightKg);
  final buffer = StringBuffer(
    'Mi progreso en FitTrack360 ($period): peso actual $current',
  );
  if (chart.points.length > 1) {
    final delta = units.formatWeightDelta(chart.periodDeltaKg);
    buffer.write(
      delta.startsWith('0 ')
          ? ', sin cambios en el periodo'
          : ', $delta en el periodo',
    );
  }
  buffer.write('.');
  return buffer.toString();
}
