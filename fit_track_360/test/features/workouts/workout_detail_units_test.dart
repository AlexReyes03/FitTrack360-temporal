import 'package:fit_track_360/core/units/measurement_units.dart';
import 'package:fit_track_360/core/units/units_preference.dart';
import 'package:fit_track_360/features/workouts/domain/workout_set.dart';
import 'package:fit_track_360/features/workouts/presentation/workout_detail_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_workouts_repository.dart';

void main() {
  testWidgets(
    'QA UX-14: el detalle abierto se redibuja al cambiar kg↔lb en Perfil',
    (tester) async {
      final previous = appUnitsPreference;
      addTearDown(() => appUnitsPreference = previous);
      final units = UnitsPreference();
      appUnitsPreference = units;

      await tester.pumpWidget(
        MaterialApp(
          home: WorkoutDetailPage(
            sessionId: 'actual',
            repository: FakeWorkoutsRepository(sessions: [fakeSession()]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1,600 kg'), findsOneWidget);
      expect(find.text('Press banca: 10 reps, 60 kg'), findsOneWidget);

      // Perfil publica el cambio mientras el detalle sigue abierto.
      units.update(const MeasurementUnits(weight: WeightUnit.lb));
      await tester.pump();

      expect(find.text('1,600 kg'), findsNothing);
      expect(find.text('3,528 lb'), findsOneWidget);
      expect(find.text('Press banca: 10 reps, 132.3 lb'), findsOneWidget);

      units.update(MeasurementUnits.metric);
      await tester.pump();
      expect(find.text('1,600 kg'), findsOneWidget);
    },
  );

  testWidgets(
    'QA UX-14: volumen en lb = Σ peso mostrado × reps (100 kg × 8 → 1764 lb)',
    (tester) async {
      final previous = appUnitsPreference;
      addTearDown(() => appUnitsPreference = previous);
      appUnitsPreference = UnitsPreference()
        ..update(const MeasurementUnits(weight: WeightUnit.lb));

      await tester.pumpWidget(
        MaterialApp(
          home: WorkoutDetailPage(
            sessionId: 'actual',
            repository: FakeWorkoutsRepository(
              sessions: [
                fakeSession(
                  sets: const [
                    WorkoutSet(exerciseName: 'Remo', weightKg: 100, reps: 8),
                  ],
                ),
                fakeSession(
                  id: 'anterior',
                  startedAt: detailStart.subtract(const Duration(days: 2)),
                  sets: const [
                    WorkoutSet(exerciseName: 'Remo', weightKg: 100, reps: 7),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Remo: 8 reps, 220.5 lb'), findsOneWidget);
      expect(find.text('1,764 lb'), findsOneWidget);
      expect(find.text('1,763.7 lb'), findsNothing);
      // Comparación: 1764 − 1543.5 = +220.5 lb (una serie más de 220.5 lb).
      expect(find.text('+220.5 lb'), findsOneWidget);
    },
  );
}
