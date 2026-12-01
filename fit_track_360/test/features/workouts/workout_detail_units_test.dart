import 'package:fit_track_360/core/units/measurement_units.dart';
import 'package:fit_track_360/core/units/units_preference.dart';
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
      expect(find.text('1600 kg'), findsOneWidget);
      expect(find.text('Press banca: 10 reps, 60 kg'), findsOneWidget);

      // Perfil publica el cambio mientras el detalle sigue abierto.
      units.update(const MeasurementUnits(weight: WeightUnit.lb));
      await tester.pump();

      expect(find.text('1600 kg'), findsNothing);
      expect(find.text('3527.4 lb'), findsOneWidget);
      expect(find.text('Press banca: 10 reps, 132.3 lb'), findsOneWidget);

      units.update(MeasurementUnits.metric);
      await tester.pump();
      expect(find.text('1600 kg'), findsOneWidget);
    },
  );
}
