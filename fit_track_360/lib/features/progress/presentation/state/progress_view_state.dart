// Tipos de estado y valores de la pantalla de Progreso. Viven fuera de
// `widgets/` para que el ViewModel no dependa de la capa visual.

import '../../../../core/units/measurement_units.dart';

/// Estado visual de cada sección de la pantalla de progreso.
enum ProgressSectionStatus { loading, data, empty, error }

/// Tono del aviso del check-in: éxito, aviso parcial (p. ej. peso guardado
/// pero foto fallida) o error. La vista lo pinta distinto.
enum ProgressFeedbackTone { success, warning, error }

/// Rangos de tiempo disponibles para la vista de progreso biométrico.
/// Las etiquetas de los chips siguen el glosario de copy (`docs/copy/glosario.md`).
enum ProgressRange {
  d7('7 días', 'Últimos 7 días'),
  d30('30 días', 'Últimos 30 días'),
  d90('90 días', 'Últimos 90 días'),
  y1('1 año', 'Último año');

  const ProgressRange(this.label, this.description);

  final String label;
  final String description;
}

/// Punto visual para la gráfica placeholder de evolución de peso.
class ProgressChartPoint {
  const ProgressChartPoint({required this.label, required this.weightKg});

  final String label;
  final double weightKg;
}

/// Datos de presentación para la tarjeta de gráfica de peso.
class ProgressChartData {
  const ProgressChartData({
    required this.currentWeightKg,
    required this.periodDeltaKg,
    required this.averageWeightKg,
    required this.points,
    this.units = MeasurementUnits.metric,
  });

  final double currentWeightKg;
  final double periodDeltaKg;
  final double averageWeightKg;
  final List<ProgressChartPoint> points;

  /// Unidades en que la vista muestra los valores (que siguen en kg).
  final MeasurementUnits units;

  ProgressChartData withUnits(MeasurementUnits units) => ProgressChartData(
    currentWeightKg: currentWeightKg,
    periodDeltaKg: periodDeltaKg,
    averageWeightKg: averageWeightKg,
    points: points,
    units: units,
  );
}

/// Registro visual de historial biométrico con variación semanal.
class ProgressHistoryEntry {
  const ProgressHistoryEntry({
    required this.dateLabel,
    required this.weightKg,
    this.weeklyDiffKg,
    this.note,
    this.units = MeasurementUnits.metric,
  });

  final String dateLabel;
  final double weightKg;
  final double? weeklyDiffKg;
  final String? note;

  /// Unidades en que la vista muestra el peso (que sigue en kg).
  final MeasurementUnits units;

  ProgressHistoryEntry withUnits(MeasurementUnits units) =>
      ProgressHistoryEntry(
        dateLabel: dateLabel,
        weightKg: weightKg,
        weeklyDiffKg: weeklyDiffKg,
        note: note,
        units: units,
      );
}

/// Datos de presentación para cada panel de comparación de fotos (Inicial / Actual).
class ProgressPhotoPreviewSlot {
  const ProgressPhotoPreviewSlot({
    required this.label,
    required this.dateLabel,
    required this.weightLabel,
    this.caption,
    this.photoId,
  });

  /// Id de la foto en `/photos` para cargar la miniatura real (si hay
  /// cargador). Sin él la tarjeta muestra un marcador.
  final String? photoId;
  final String label;
  final String dateLabel;
  final String weightLabel;
  final String? caption;
}

/// Check-in validado por el formulario: [weightKg] ya es finito y está en
/// rango (ver `validateBodyWeightKg`).
class ProgressCheckInDraft {
  const ProgressCheckInDraft({
    required this.weightKg,
    required this.notesText,
    required this.hasPhotoSelected,
    this.bodyFatPercent,
    this.waistCm,
  });

  final double weightKg;
  final String notesText;
  final bool hasPhotoSelected;
  final double? bodyFatPercent;
  final double? waistCm;
}
