import 'package:fit_track_360/core/units/measurement_units.dart';
import 'package:fit_track_360/features/progress/presentation/progress_share_message.dart';
import 'package:fit_track_360/features/progress/presentation/state/progress_view_state.dart';
import 'package:flutter_test/flutter_test.dart';

ProgressChartData _chart({
  double current = 74.2,
  double delta = -1.4,
  int points = 2,
  MeasurementUnits units = MeasurementUnits.metric,
}) => ProgressChartData(
  currentWeightKg: current,
  periodDeltaKg: delta,
  averageWeightKg: current,
  points: [
    for (var i = 0; i < points; i++)
      ProgressChartPoint(label: '$i', weightKg: current),
  ],
  units: units,
);

void main() {
  test('resume el peso actual y la diferencia del rango', () {
    expect(
      progressShareMessage(range: ProgressRange.d30, chart: _chart()),
      'Mi progreso en FitTrack360 (últimos 30 días): peso actual 74.2 kg, '
      '−1.4 kg en el periodo.',
    );
  });

  test('respeta libras y el rango de un año', () {
    final message = progressShareMessage(
      range: ProgressRange.y1,
      chart: _chart(
        current: 70,
        delta: 2,
        units: const MeasurementUnits(weight: WeightUnit.lb),
      ),
    );
    expect(message, contains('(último año)'));
    expect(message, contains('peso actual 154.3 lb, +4.4 lb en el periodo.'));
  });

  test('sin cambio de peso no muestra «0 kg»', () {
    expect(
      progressShareMessage(range: ProgressRange.d7, chart: _chart(delta: 0)),
      endsWith('peso actual 74.2 kg, sin cambios en el periodo.'),
    );
  });

  test('con una sola medición omite la diferencia', () {
    expect(
      progressShareMessage(range: ProgressRange.d7, chart: _chart(points: 1)),
      'Mi progreso en FitTrack360 (últimos 7 días): peso actual 74.2 kg.',
    );
  });

  test('sin mediciones envía la invitación genérica', () {
    expect(
      progressShareMessage(range: ProgressRange.d30),
      progressShareFallbackMessage,
    );
    expect(
      progressShareMessage(range: ProgressRange.d30, chart: _chart(points: 0)),
      progressShareFallbackMessage,
    );
  });
}
