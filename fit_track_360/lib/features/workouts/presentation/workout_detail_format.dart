/// Textos de presentación del detalle de sesión (sin lógica de negocio).
library;

import '../../../core/format/app_format.dart';
import '../../../core/units/measurement_units.dart';
import '../../../core/units/units_preference.dart';
import '../domain/workout_summary.dart';

String formatDuration(Duration? duration) {
  if (duration == null) return 'Sin registrar';
  final minutes = duration.inMinutes;
  if (minutes < 60) return '$minutes min';
  final rest = minutes % 60;
  return rest == 0 ? '${minutes ~/ 60} h' : '${minutes ~/ 60} h $rest min';
}

/// Peso que el API manda en [kg], en la unidad elegida en Perfil (UX-14):
/// 1 decimal y sin «.0» en enteros (`60 kg`, `62.5 kg`, `132.3 lb`).
String formatKg(double kg, {MeasurementUnits? units}) =>
    (units ?? appUnitsPreference.value).formatWeight(kg, trimZero: true);

/// Volumen de la sesión en la unidad elegida: Σ peso mostrado × reps, para
/// que cuadre con las series (100 kg × 8 → `1764 lb`).
String formatVolume(WorkoutSummary summary, {MeasurementUnits? units}) {
  final u = units ?? appUnitsPreference.value;
  return u.formatWeightVolume(summary.volumeIn(u));
}

/// Diferencia de volumen con signo, con la misma regla que [formatVolume].
String formatVolumeDelta(
  WorkoutComparison comparison, {
  MeasurementUnits? units,
}) {
  final u = units ?? appUnitsPreference.value;
  final delta = comparison.volumeDeltaIn(u);
  return '${_sign(delta)}${u.formatWeightVolume(delta.abs())}';
}

String formatDateTime(DateTime value) {
  final local = value.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year} '
      '${two(local.hour)}:${two(local.minute)}';
}

/// Plural de series según el glosario ([AppFormat.sets]).
String formatSetCount(int count) => AppFormat.sets(count);

String _sign(num value) => value > 0 ? '+' : (value < 0 ? '−' : '');

String formatDurationDelta(Duration? delta) {
  if (delta == null) return 'Sin dato';
  final minutes = delta.inMinutes;
  return '${_sign(minutes)}${minutes.abs()} min';
}

String formatKgDelta(double delta) => '${_sign(delta)}${formatKg(delta.abs())}';

String formatIntDelta(int delta) => '${_sign(delta)}${delta.abs()}';
