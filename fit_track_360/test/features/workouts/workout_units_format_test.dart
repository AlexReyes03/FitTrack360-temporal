import 'package:fit_track_360/core/units/measurement_units.dart';
import 'package:fit_track_360/core/units/units_preference.dart';
import 'package:fit_track_360/features/workouts/presentation/workout_detail_format.dart';
import 'package:fit_track_360/features/workouts/presentation/workout_share_text.dart';
import 'package:fit_track_360/features/workouts/domain/workout_set.dart';
import 'package:fit_track_360/features/workouts/domain/workout_summary.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const pounds = MeasurementUnits(weight: WeightUnit.lb);

  test('formatKg mantiene kg por defecto (sin «.0» en enteros)', () {
    expect(formatKg(60, units: MeasurementUnits.metric), '60 kg');
    expect(formatKg(62.5, units: MeasurementUnits.metric), '62.5 kg');
  });

  test('formatKg convierte a lb con 1 decimal', () {
    expect(formatKg(60, units: pounds), '132.3 lb');
    expect(formatKg(45.359237, units: pounds), '100 lb');
  });

  test('formatKgDelta conserva el signo en la unidad elegida', () {
    final previous = appUnitsPreference;
    addTearDown(() => appUnitsPreference = previous);
    appUnitsPreference = UnitsPreference()..update(pounds);

    expect(formatKgDelta(10), '+22 lb');
    expect(formatKgDelta(-10), '−22 lb');
  });

  test('sin unidades explícitas usa la preferencia de la app', () {
    final previous = appUnitsPreference;
    addTearDown(() => appUnitsPreference = previous);
    appUnitsPreference = UnitsPreference()..update(pounds);

    expect(formatKg(100), '220.5 lb');
    final text = buildWorkoutShareText(
      WorkoutSummary(
        startedAt: DateTime(2026, 11, 20, 18),
        duration: const Duration(minutes: 30),
        volumeKg: 1000,
        setCount: 1,
        sets: const [WorkoutSet(exerciseName: 'Remo', weightKg: 100, reps: 10)],
        exercises: const [],
        setsPerExercise: const {},
        notes: null,
      ),
    );
    expect(text, contains('Volumen: 2,205 lb'));
  });
}
